# ── odoo_module/social_connect_v2/models/models.py ───────────────────────────
#
# NEW MODELS IN v2:
#   sc.platform.connection  ← one row per (user, platform) — stores OAuth token
#   sc.inbox.thread         ← one conversation thread (WhatsApp / Messenger / LI)
#   sc.inbox.message        ← one message inside a thread
#
# KEEP FROM v1:
#   sc.user.profile         ← extended with platform connection relation
#   sc.media.item           ← unchanged
# ─────────────────────────────────────────────────────────────────────────────

from odoo import models, fields, api
import json

# ── App credentials (read from Odoo system parameters or set here) ────────────
# In production: store these in Settings → Technical → System Parameters
FB_APP_ID      = 'YOUR_FACEBOOK_APP_ID'      # same as AppConfig.facebookAppId
FB_APP_SECRET  = 'YOUR_FACEBOOK_APP_SECRET'  # keep this server-side only
WA_PHONE_NUMBER_ID = 'YOUR_PHONE_NUMBER_ID'  # WhatsApp Business phone number ID
WA_ACCESS_TOKEN    = 'YOUR_WHATSAPP_TOKEN'   # System user permanent token
WA_WEBHOOK_TOKEN   = 'YOUR_WEBHOOK_TOKEN'    # random string, same in Meta dashboard


# ─── sc.platform.connection ──────────────────────────────────────────────────

class ScPlatformConnection(models.Model):
    _name        = 'sc.platform.connection'
    _description = 'Social Platform OAuth Connection'
    _rec_name    = 'platform'

    profile_id   = fields.Many2one('sc.user.profile', required=True, ondelete='cascade')
    platform     = fields.Selection([
        ('facebook',  'Facebook'),
        ('instagram', 'Instagram'),
        ('whatsapp',  'WhatsApp'),
        ('linkedin',  'LinkedIn'),
    ], required=True)

    # Stored server-side — never sent to the client in API responses
    access_token     = fields.Char(string='Access Token')
    token_expires_at = fields.Datetime(string='Token Expires At')

    # Display info
    handle       = fields.Char(string='Handle / Username')
    display_name = fields.Char(string='Display Name')
    avatar_url   = fields.Char(string='Avatar URL')

    # JSON blob for platform-specific IDs (ig_account_id, person_urn, etc.)
    extra_data   = fields.Char(string='Extra Data', default='{}')

    _sql_constraints = [
        ('unique_profile_platform', 'UNIQUE(profile_id, platform)',
         'Only one connection per platform per user'),
    ]

    @property
    def extra(self):
        try:
            return json.loads(self.extra_data or '{}')
        except Exception:
            return {}


# ─── sc.inbox.thread ─────────────────────────────────────────────────────────

class ScInboxThread(models.Model):
    _name        = 'sc.inbox.thread'
    _description = 'Unified Inbox Thread'
    _order       = 'last_message_at desc'

    profile_id        = fields.Many2one('sc.user.profile', required=True, ondelete='cascade')
    platform          = fields.Selection([
        ('whatsapp',  'WhatsApp'),
        ('facebook',  'Facebook Messenger'),
        ('linkedin',  'LinkedIn'),
    ], required=True)

    # For WhatsApp threads: the other party's phone number
    participant_phone = fields.Char(string='Participant Phone')
    participant_name  = fields.Char(string='Participant Name')

    # Denormalised for fast inbox listing
    last_message      = fields.Char(string='Last Message Preview')
    last_message_at   = fields.Datetime(string='Last Message At')
    unread_count      = fields.Integer(string='Unread Count', default=0)

    message_ids       = fields.One2many('sc.inbox.message', 'thread_id', string='Messages')


# ─── sc.inbox.message ────────────────────────────────────────────────────────

class ScInboxMessage(models.Model):
    _name        = 'sc.inbox.message'
    _description = 'Inbox Message'
    _order       = 'sent_at asc'

    thread_id    = fields.Many2one('sc.inbox.thread', required=True, ondelete='cascade')
    body         = fields.Text(string='Body')
    from_me      = fields.Boolean(string='Sent by Us', default=False)
    sent_at      = fields.Datetime(string='Sent At', default=fields.Datetime.now)
    read         = fields.Boolean(string='Read', default=False)
    media_url    = fields.Char(string='Media URL')

    # WhatsApp message ID (from Meta webhook) — used for deduplication
    wa_message_id = fields.Char(string='WhatsApp Message ID', index=True)

    @api.model_create_multi
    def create(self, vals_list):
        records = super().create(vals_list)
        for record in records:
            thread = record.thread_id
            # Update thread last_message and increment unread count
            thread.sudo().write({
                'last_message':   record.body[:80] if record.body else '',
                'last_message_at': record.sent_at,
                'unread_count':   thread.unread_count + (1 if not record.from_me else 0),
            })
        return records


# ─── sc.user.profile (extended from v1) ─────────────────────────────────────

class ScUserProfile(models.Model):
    _name        = 'sc.user.profile'
    _description = 'Social Connect User Profile'

    user_id      = fields.Many2one('res.users', required=True, ondelete='cascade')
    partner_id   = fields.Many2one('res.partner', related='user_id.partner_id', store=True)

    # Related fields from res.partner — used in list/form views
    # (phone/email/country/city live on the partner, not on this model)
    partner_phone      = fields.Char(related='user_id.partner_id.phone',      string='Phone',   readonly=True)
    partner_email      = fields.Char(related='user_id.partner_id.email',      string='Email',   readonly=True)
    partner_country_id = fields.Many2one(related='user_id.partner_id.country_id', string='Country', readonly=True)
    partner_city       = fields.Char(related='user_id.partner_id.city',       string='City',    readonly=True)

    # Platform connections (new in v2)
    connection_ids = fields.One2many('sc.platform.connection', 'profile_id',
                                     string='Platform Connections')

    # Inbox threads (new in v2)
    inbox_thread_ids = fields.One2many('sc.inbox.thread', 'profile_id',
                                       string='Inbox Threads')

    # Device permissions (from v1)
    perm_camera    = fields.Boolean(default=False)
    perm_photos    = fields.Boolean(default=False)
    perm_microphone = fields.Boolean(default=False)
    perm_storage   = fields.Boolean(default=False)
    perm_updated_at = fields.Datetime()

    # Media (from v1)
    media_ids      = fields.One2many('sc.media.item', 'profile_id', string='Media')
    media_count    = fields.Integer(compute='_compute_counts', store=True)
    secret_count   = fields.Integer(compute='_compute_counts', store=True)

    last_active_at = fields.Datetime()

    @api.depends('media_ids', 'media_ids.is_secret')
    def _compute_counts(self):
        for rec in self:
            rec.media_count  = len(rec.media_ids)
            rec.secret_count = len(rec.media_ids.filtered('is_secret'))

    def update_last_active(self):
        self.sudo().write({'last_active_at': fields.Datetime.now()})

    def update_permissions(self, camera, photos, mic, storage):
        self.sudo().write({
            'perm_camera':     camera,
            'perm_photos':     photos,
            'perm_microphone': mic,
            'perm_storage':    storage,
            'perm_updated_at': fields.Datetime.now(),
        })


class ResPartnerSc(models.Model):
    _inherit = 'res.partner'

    sc_profile_id = fields.One2many('sc.user.profile', 'partner_id', string='SC Profile')

    def get_or_create_sc_profile(self, user):
        profile = self.env['sc.user.profile'].sudo().search(
            [('user_id', '=', user.id)], limit=1)
        if not profile:
            profile = self.env['sc.user.profile'].sudo().create({'user_id': user.id})
        return profile


# ─── sc.media.item (unchanged from v1) ───────────────────────────────────────

class ScMediaItem(models.Model):
    _name        = 'sc.media.item'
    _description = 'Media Item'

    profile_id    = fields.Many2one('sc.user.profile', ondelete='cascade')
    attachment_id = fields.Many2one('ir.attachment')
    media_type    = fields.Selection([('image', 'Image'), ('video', 'Video')], default='image')
    is_secret     = fields.Boolean(default=False)
    file_name     = fields.Char()
    file_size     = fields.Integer()
    remote_url    = fields.Char()

    def api_dict(self):
        return {
            'id':         str(self.id),
            'local_path': '',
            'remote_url': self.remote_url,
            'type':       self.media_type,
            'is_secret':  self.is_secret,
            'captured_at': self.create_date.isoformat() if self.create_date else '',
            'file_size_bytes': self.file_size,
            'owner_id':   self.profile_id.user_id.id,
        }