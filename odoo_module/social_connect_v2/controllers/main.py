# ── odoo_module/social_connect_v2/controllers/main.py ────────────────────────
#
# NEW ENDPOINTS ADDED IN v2:
#
#   POST /api/social_connect/platform/connect       ← store OAuth token per platform
#   POST /api/social_connect/platform/disconnect    ← revoke + remove token
#   GET  /api/social_connect/platform/connections   ← return connection status
#   GET  /api/social_connect/feed                   ← unified feed from all platforms
#   POST /api/social_connect/feed/like              ← like/unlike a post
#   POST /api/social_connect/feed/post              ← create post on 1+ platforms
#   GET  /api/social_connect/inbox                  ← unified message threads
#   GET  /api/social_connect/inbox/<thread_id>      ← messages in a thread
#   POST /api/social_connect/inbox/send             ← send a message
#   GET  /api/social_connect/contacts               ← merged cross-platform contacts
#   POST /api/social_connect/whatsapp/webhook       ← Meta webhook push receiver
#   GET  /api/social_connect/whatsapp/webhook       ← Meta webhook verification
#
# EXTERNAL API CALLS MADE BY ODOO (server-side, tokens never leave the server):
#   Facebook Graph API  → graph.facebook.com/v19.0/
#   Instagram Graph API → same base URL, different endpoints
#   LinkedIn API        → api.linkedin.com/v2/
#   WhatsApp Cloud API  → graph.facebook.com/v19.0/{phone_number_id}/messages
# ─────────────────────────────────────────────────────────────────────────────

import json
import base64
import requests
from datetime import datetime, timedelta
from odoo import http, fields
from odoo.http import request, Response
from odoo.exceptions import AccessError


# ─── Helpers ─────────────────────────────────────────────────────────────────

def _json_response(data=None, error=None, status=200):
    body = {'status': 'success', 'data': data} if error is None \
        else {'status': 'error', 'error': error}
    return Response(
        json.dumps(body, default=str),
        status=status,
        mimetype='application/json',
        headers={'Access-Control-Allow-Origin': '*'},
    )


def _cors_options():
    return Response('', status=204, headers={
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    })


def _get_user_and_profile():
    """Return (res.users record, sc.user.profile record) for the current session."""
    uid = request.session.uid
    if not uid:
        raise AccessError('Not authenticated')
    user = request.env['res.users'].sudo().browse(uid)
    profile = user.partner_id.get_or_create_sc_profile(user)
    return user, profile


GRAPH_BASE = 'https://graph.facebook.com/v19.0'
LINKEDIN_BASE = 'https://api.linkedin.com/v2'


# ─── Controller ──────────────────────────────────────────────────────────────

class ScMainController(http.Controller):

    # ══════════════════════════════════════════════════════════════════════════
    # AUTH (unchanged from v1)
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/register', type='http', auth='none',
                methods=['POST', 'OPTIONS'], csrf=False)
    def register(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        data = json.loads(request.httprequest.data or '{}')
        first = data.get('first_name', '').strip()
        last  = data.get('last_name',  '').strip()
        phone = data.get('phone',      '').strip()
        email = data.get('email',      '').strip()
        pwd   = data.get('password',   '')
        if not first or not last or not phone:
            return _json_response(error='first_name, last_name, phone required', status=422)
        if not pwd or len(pwd) < 8:
            return _json_response(error='Password must be ≥ 8 characters', status=422)
        domain = [('phone', '=', phone)]
        if email:
            domain = ['|', ('phone', '=', phone), ('email', '=', email)]
        existing = request.env['res.partner'].sudo().search(domain, limit=1)
        if existing:
            return _json_response(error='Account already exists', status=409)
        partner = request.env['res.partner'].sudo().create({
            'name': f'{first} {last}', 'phone': phone, 'email': email or False,
        })
        main_company = request.env.ref('base.main_company', raise_if_not_found=False) \
            or request.env['res.company'].sudo().search([], limit=1)
        admin_user = request.env.ref('base.user_admin')
        user = request.env['res.users'].sudo().with_user(admin_user).create({
            'name': f'{first} {last}', 'login': email or phone,
            'email': email or False, 'partner_id': partner.id, 'password': pwd,
            'company_id': main_company.id,
            'company_ids': [(6, 0, [main_company.id])],
            'groups_id': [(6, 0, [request.env.ref('base.group_portal').id])],
        })
        profile = partner.get_or_create_sc_profile(user)
        
        db = request.session.db or request.httprequest.environ.get('HTTP_X_ODOO_DBNAME')
        if not db:
            from odoo.tools import config
            db = config.get('db_name')
        from odoo.service import common as odoo_common
        uid_auth = odoo_common.exp_authenticate(db, user.login, pwd, {})
        if uid_auth:
            request.session.db = db
            request.session.uid = uid_auth
            request.session.login = user.login

        result = _user_dict(user, profile)
        result['session_id'] = request.session.sid
        return _json_response(result)

    @http.route('/api/social_connect/login', type='http', auth='none',
                methods=['POST', 'OPTIONS'], csrf=False)
    def login(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        data  = json.loads(request.httprequest.data or '{}')
        login = data.get('login', '').strip()
        pwd   = data.get('password', '')
        if not login or not pwd:
            return _json_response(error='login and password required', status=422)
        db = request.session.db or request.httprequest.environ.get('HTTP_X_ODOO_DBNAME')
        if not db:
            from odoo.tools import config
            db = config.get('db_name')
        from odoo.service import common as odoo_common
        uid = odoo_common.exp_authenticate(db, login, pwd, {})
        if not uid:
            return _json_response(error='Invalid credentials', status=401)
        request.session.db    = db
        request.session.uid   = uid
        request.session.login = login
        user    = request.env['res.users'].sudo().browse(uid)
        profile = user.partner_id.get_or_create_sc_profile(user)
        result  = _user_dict(user, profile)
        result['session_id'] = request.session.sid
        return _json_response(result)

    @http.route('/api/social_connect/profile', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def get_profile(self):
        user, profile = _get_user_and_profile()
        return _json_response(_user_dict(user, profile))

    @http.route('/api/social_connect/logout', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def logout(self):
        request.session.logout()
        return _json_response({'logged_out': True})

    # ══════════════════════════════════════════════════════════════════════════
    # PLATFORM CONNECTIONS
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/platform/connect', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def platform_connect(self):
        """
        Receive an OAuth access token from the Flutter app and:
        1. For Facebook: exchange short-lived → long-lived token (60 days)
        2. For Instagram: fetch the linked IG business account using the FB token
        3. For LinkedIn: store as-is (already exchanged server-side)
        4. For WhatsApp: register the user's phone number
        Store everything in sc.platform.connection.
        """
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()

        data         = json.loads(request.httprequest.data or '{}')
        platform     = data.get('platform', '')
        access_token = data.get('access_token', '')
        handle       = data.get('handle', '')
        display_name = data.get('display_name', '')
        avatar_url   = data.get('avatar_url')

        user, profile = _get_user_and_profile()

        if platform == 'facebook':
            # Exchange short-lived token for a long-lived token
            long_token, expires_in = _exchange_fb_long_lived_token(access_token)
            if not long_token:
                return _json_response(error='Failed to exchange Facebook token', status=400)

            # Fetch real profile data from Graph API
            fb_me = _fb_graph_get('/me', long_token,
                fields='id,name,email,picture.type(large)')
            display_name = fb_me.get('name', display_name)
            handle       = fb_me.get('email', handle)
            avatar_url   = fb_me.get('picture', {}).get('data', {}).get('url', avatar_url)

            _upsert_platform_connection(profile, platform, long_token,
                handle, display_name, avatar_url, expires_in)

        elif platform == 'instagram':
            # The Flutter app sends a Facebook token with instagram_basic scope.
            # Use it to find the IG business account linked to the user's page.
            long_token, _ = _exchange_fb_long_lived_token(access_token)
            pages = _fb_graph_get('/me/accounts', long_token or access_token)
            ig_account_id = None
            ig_username   = None
            for page in pages.get('data', []):
                page_token = page.get('access_token', '')
                ig_data = _fb_graph_get(
                    f"/{page['id']}",
                    page_token,
                    fields='instagram_business_account'
                )
                ig_biz = ig_data.get('instagram_business_account')
                if ig_biz:
                    ig_account_id = ig_biz['id']
                    ig_profile = _fb_graph_get(
                        f'/{ig_account_id}', page_token,
                        fields='username,profile_picture_url')
                    ig_username = ig_profile.get('username', '')
                    avatar_url  = ig_profile.get('profile_picture_url', avatar_url)
                    break

            if not ig_account_id:
                return _json_response(
                    error='No Instagram Business account found linked to your Facebook Page. '
                          'Connect your IG account to a Facebook Page first.',
                    status=404,
                )

            _upsert_platform_connection(
                profile, 'instagram', long_token or access_token,
                f'@{ig_username}', ig_username, avatar_url,
                extra={'ig_account_id': ig_account_id},
            )
            handle       = f'@{ig_username}'
            display_name = ig_username

        elif platform == 'linkedin':
            # Token already exchanged by server during LinkedIn OAuth callback
            # (see: GET /api/social_connect/linkedin/callback)
            # Here we just store it directly.
            li_me = _linkedin_get('/me', access_token,
                fields='id,localizedFirstName,localizedLastName,profilePicture')
            first = li_me.get('localizedFirstName', '')
            last  = li_me.get('localizedLastName', '')
            display_name = f'{first} {last}'.strip() or display_name

            _upsert_platform_connection(profile, 'linkedin', access_token,
                handle, display_name, avatar_url,
                extra={'person_urn': f'urn:li:person:{li_me.get("id", "")}'})

        elif platform == 'whatsapp':
            # Register the phone number — no per-user token for WA Business API
            _upsert_platform_connection(profile, 'whatsapp', '',
                handle, display_name, avatar_url)

        else:
            return _json_response(error=f'Unknown platform: {platform}', status=400)

        conn = request.env['sc.platform.connection'].sudo().search([
            ('profile_id', '=', profile.id),
            ('platform',   '=', platform),
        ], limit=1)

        return _json_response({
            'platform':     platform,
            'connected':    True,
            'handle':       handle,
            'display_name': display_name,
            'avatar_url':   avatar_url,
            'connected_at': conn.write_date.isoformat() if conn else None,
        })

    @http.route('/api/social_connect/platform/disconnect', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def platform_disconnect(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        data     = json.loads(request.httprequest.data or '{}')
        platform = data.get('platform', '')
        _, profile = _get_user_and_profile()
        conn = request.env['sc.platform.connection'].sudo().search([
            ('profile_id', '=', profile.id),
            ('platform', '=', platform),
        ], limit=1)
        if conn:
            conn.unlink()
        return _json_response({'disconnected': True})

    @http.route('/api/social_connect/platform/connections', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def platform_connections(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        _, profile = _get_user_and_profile()
        conns = request.env['sc.platform.connection'].sudo().search([
            ('profile_id', '=', profile.id),
        ])
        connected_platforms = {c.platform for c in conns}
        result = []
        for platform in ['facebook', 'instagram', 'whatsapp', 'linkedin']:
            conn = next((c for c in conns if c.platform == platform), None)
            result.append({
                'platform':     platform,
                'connected':    platform in connected_platforms,
                'handle':       conn.handle if conn else None,
                'display_name': conn.display_name if conn else None,
                'avatar_url':   conn.avatar_url if conn else None,
                'connected_at': conn.write_date.isoformat() if conn else None,
            })
        return _json_response(result)

    # ══════════════════════════════════════════════════════════════════════════
    # UNIFIED FEED
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/feed', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def get_feed(self):
        """
        Fetch posts from all connected platforms and return as a unified list.

        Facebook: GET /me/feed (Graph API)
        Instagram: GET /{ig-user-id}/media (Graph API)
        LinkedIn:  GET /ugcPosts?authors=urn:li:person:{id} (LinkedIn API)
        WhatsApp:  No feed — skipped
        """
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()

        args      = request.httprequest.args
        platforms = args.get('platforms', 'all')
        page      = int(args.get('page', 1))
        limit     = int(args.get('limit', 20))
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}

        posts = []

        # ── Facebook feed ────────────────────────────────────────────────────
        if _should_include('facebook', platforms) and 'facebook' in conns:
            fb_conn = conns['facebook']
            fb_data = _fb_graph_get('/me/feed', fb_conn.access_token,
                fields='id,message,full_picture,story,created_time,permalink_url,'
                       'likes.summary(true),comments.summary(true)')
            for post in fb_data.get('data', []):
                posts.append({
                    'id':            f'fb_{post["id"]}',
                    'platform':      'facebook',
                    'author_name':   fb_conn.display_name or 'Me',
                    'author_avatar': fb_conn.avatar_url,
                    'text':          post.get('message') or post.get('story', ''),
                    'media_urls':    [post['full_picture']] if post.get('full_picture') else [],
                    'type':          'photo' if post.get('full_picture') else 'text',
                    'like_count':    post.get('likes', {}).get('summary', {}).get('total_count', 0),
                    'comment_count': post.get('comments', {}).get('summary', {}).get('total_count', 0),
                    'liked':         False,
                    'posted_at':     post.get('created_time', ''),
                    'post_url':      post.get('permalink_url'),
                })

        # ── Instagram media ──────────────────────────────────────────────────
        if _should_include('instagram', platforms) and 'instagram' in conns:
            ig_conn = conns['instagram']
            ig_id   = ig_conn.extra_data.get('ig_account_id') if ig_conn.extra_data else None
            if ig_id:
                ig_data = _fb_graph_get(f'/{ig_id}/media', ig_conn.access_token,
                    fields='id,caption,media_type,media_url,thumbnail_url,'
                           'timestamp,permalink,like_count,comments_count')
                for post in ig_data.get('data', []):
                    posts.append({
                        'id':            f'ig_{post["id"]}',
                        'platform':      'instagram',
                        'author_name':   ig_conn.display_name or 'Me',
                        'author_handle': ig_conn.handle,
                        'author_avatar': ig_conn.avatar_url,
                        'text':          post.get('caption', ''),
                        'media_urls':    [post.get('media_url', '')] if post.get('media_url') else [],
                        'type':          'video' if post.get('media_type') == 'VIDEO' else 'photo',
                        'like_count':    post.get('like_count', 0),
                        'comment_count': post.get('comments_count', 0),
                        'liked':         False,
                        'posted_at':     post.get('timestamp', ''),
                        'post_url':      post.get('permalink'),
                    })

        # ── LinkedIn posts ────────────────────────────────────────────────────
        if _should_include('linkedin', platforms) and 'linkedin' in conns:
            li_conn    = conns['linkedin']
            person_urn = li_conn.extra_data.get('person_urn') if li_conn.extra_data else None
            if person_urn:
                li_data = _linkedin_get('/ugcPosts', li_conn.access_token,
                    params={'q': 'authors', 'authors': f'List({person_urn})', 'count': limit})
                for post in li_data.get('elements', []):
                    spec = post.get('specificContent', {}).get('com.linkedin.ugc.ShareContent', {})
                    media = spec.get('media', [])
                    posts.append({
                        'id':            f'li_{post["id"]}',
                        'platform':      'linkedin',
                        'author_name':   li_conn.display_name or 'Me',
                        'author_avatar': li_conn.avatar_url,
                        'text':          spec.get('shareCommentary', {}).get('text', ''),
                        'media_urls':    [m.get('originalUrl', '') for m in media if m.get('originalUrl')],
                        'type':          'article' if media else 'text',
                        'like_count':    post.get('socialDetail', {}).get('totalSocialActivityCounts', {}).get('likeCount', 0),
                        'comment_count': post.get('socialDetail', {}).get('totalSocialActivityCounts', {}).get('commentCount', 0),
                        'liked':         False,
                        'posted_at':     _ms_to_iso(post.get('firstPublishedAt', 0)),
                        'post_url':      None,
                    })

        # Sort all posts newest-first
        posts.sort(key=lambda p: p.get('posted_at', ''), reverse=True)

        # Paginate
        start = (page - 1) * limit
        return _json_response(posts[start:start + limit])

    @http.route('/api/social_connect/feed/like', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def like_post(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        data     = json.loads(request.httprequest.data or '{}')
        post_id  = data.get('post_id', '')
        platform = data.get('platform', '')
        like     = data.get('like', True)
        _, profile = _get_user_and_profile()
        conn = request.env['sc.platform.connection'].sudo().search([
            ('profile_id', '=', profile.id), ('platform', '=', platform)
        ], limit=1)
        if not conn:
            return _json_response(error='Platform not connected', status=400)

        # Strip platform prefix from ID (e.g. 'fb_12345' → '12345')
        raw_id = post_id.split('_', 1)[-1]

        if platform == 'facebook':
            if like:
                _fb_graph_post(f'/{raw_id}/likes', conn.access_token)
            else:
                requests.delete(
                    f'{GRAPH_BASE}/{raw_id}/likes',
                    params={'access_token': conn.access_token},
                )
        elif platform == 'linkedin':
            # LinkedIn uses the socialActions API
            encoded_id = raw_id.replace(':', '%3A')
            if like:
                _linkedin_post(
                    f'/socialActions/{encoded_id}/likes',
                    conn.access_token,
                    body={'actor': conn.extra_data.get('person_urn', ''),
                          'object': raw_id},
                )

        return _json_response({'liked': like})

    @http.route('/api/social_connect/feed/post', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def create_post(self):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        form      = request.httprequest.form
        text      = form.get('text', '')
        platforms = form.get('platforms', '').split(',')
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}
        results = {}

        if 'facebook' in platforms and 'facebook' in conns:
            resp = _fb_graph_post('/me/feed', conns['facebook'].access_token,
                body={'message': text})
            results['facebook'] = resp.get('id')

        if 'instagram' in platforms and 'instagram' in conns:
            ig_id = conns['instagram'].extra_data.get('ig_account_id')
            if ig_id:
                # IG requires a media container first (for images) or a text post
                # Text-only posts aren't supported on IG — skip gracefully
                results['instagram'] = 'text_not_supported'

        if 'linkedin' in platforms and 'linkedin' in conns:
            li_conn    = conns['linkedin']
            person_urn = li_conn.extra_data.get('person_urn', '')
            resp = _linkedin_post('/ugcPosts', li_conn.access_token, body={
                'author': person_urn,
                'lifecycleState': 'PUBLISHED',
                'specificContent': {
                    'com.linkedin.ugc.ShareContent': {
                        'shareCommentary': {'text': text},
                        'shareMediaCategory': 'NONE',
                    }
                },
                'visibility': {'com.linkedin.ugc.MemberNetworkVisibility': 'PUBLIC'},
            })
            results['linkedin'] = resp.get('id')

        return _json_response({'posted_to': results})

    # ══════════════════════════════════════════════════════════════════════════
    # UNIFIED INBOX
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/inbox', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def get_inbox(self):
        """
        WhatsApp: messages stored in sc.inbox.thread (pushed by webhook)
        Facebook Messenger: GET /{page-id}/conversations (Graph API)
        LinkedIn: GET /conversations (LinkedIn Messaging API)
        """
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()

        args      = request.httprequest.args
        platforms = args.get('platforms', 'all')
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}
        threads = []

        # ── WhatsApp threads (stored in Odoo by webhook) ──────────────────
        if _should_include('whatsapp', platforms):
            wa_threads = request.env['sc.inbox.thread'].sudo().search([
                ('profile_id', '=', profile.id),
                ('platform', '=', 'whatsapp'),
            ], order='last_message_at desc', limit=50)
            for t in wa_threads:
                threads.append(_thread_dict(t))

        # ── Facebook Messenger threads ──────────────────────────────────────
        if _should_include('facebook', platforms) and 'facebook' in conns:
            fb_conn = conns['facebook']
            pages   = _fb_graph_get('/me/accounts', fb_conn.access_token)
            for page in pages.get('data', [])[:1]:  # use first page
                page_token = page.get('access_token', fb_conn.access_token)
                convs = _fb_graph_get(
                    f"/{page['id']}/conversations",
                    page_token,
                    fields='id,updated_time,unread_count,participants,'
                           'messages.limit(1){message,from,created_time}',
                )
                for conv in convs.get('data', []):
                    parts = conv.get('participants', {}).get('data', [])
                    other = next((p for p in parts if str(p['id']) != str(page['id'])), {})
                    msgs  = conv.get('messages', {}).get('data', [])
                    last  = msgs[0] if msgs else {}
                    threads.append({
                        'id':                 f"fb_{conv['id']}",
                        'platform':           'facebook',
                        'participant_name':   other.get('name', 'Unknown'),
                        'participant_avatar': None,
                        'last_message':       last.get('message', ''),
                        'last_message_at':    conv.get('updated_time', ''),
                        'unread_count':       conv.get('unread_count', 0),
                        'is_group':           False,
                    })

        # ── LinkedIn messages ─────────────────────────────────────────────
        if _should_include('linkedin', platforms) and 'linkedin' in conns:
            li_conn  = conns['linkedin']
            li_convs = _linkedin_get('/conversations', li_conn.access_token,
                params={'q': 'participant', 'count': 20})
            for conv in li_convs.get('elements', []):
                receipts   = conv.get('receipts', [])
                other_part = receipts[0] if receipts else {}
                events = conv.get('events', {}).get('elements', [])
                last   = events[0].get('eventContent', {}).get(
                    'com.linkedin.voyager.messaging.event.MessageEvent', {}) if events else {}
                threads.append({
                    'id':                 f"li_{conv.get('entityUrn', '').split(':')[-1]}",
                    'platform':           'linkedin',
                    'participant_name':   other_part.get('participantType',
                        {}).get('member', {}).get('firstName', {}).get('text', 'LinkedIn Contact'),
                    'participant_avatar': None,
                    'last_message':       last.get('attributedBody', {}).get('text', ''),
                    'last_message_at':    _ms_to_iso(conv.get('lastActivityAt', 0)),
                    'unread_count':       conv.get('unreadCount', 0),
                    'is_group':           False,
                })

        # Sort by most recent
        threads.sort(key=lambda t: t.get('last_message_at', ''), reverse=True)
        return _json_response(threads)

    @http.route('/api/social_connect/inbox/<string:thread_id>', type='http',
                auth='user', methods=['GET', 'OPTIONS'], csrf=False)
    def get_thread_messages(self, thread_id):
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}

        messages = []

        if thread_id.startswith('wa_') or thread_id.startswith('whatsapp_'):
            # WhatsApp thread stored in Odoo
            raw_id = thread_id.split('_', 1)[-1]
            thread = request.env['sc.inbox.thread'].sudo().browse(int(raw_id))
            msgs   = request.env['sc.inbox.message'].sudo().search([
                ('thread_id', '=', thread.id)
            ], order='sent_at asc')
            for m in msgs:
                messages.append({
                    'id': str(m.id), 'thread_id': thread_id,
                    'body': m.body, 'from_me': m.from_me,
                    'sent_at': m.sent_at.isoformat(), 'read': m.read,
                })
            return _json_response({
                'id': thread_id,
                'platform': 'whatsapp',
                'participant_name': thread.participant_name,
                'messages': messages,
            })

        elif thread_id.startswith('fb_') and 'facebook' in conns:
            fb_conn = conns['facebook']
            raw_id  = thread_id[3:]
            pages   = _fb_graph_get('/me/accounts', fb_conn.access_token)
            page    = pages.get('data', [{}])[0]
            page_token = page.get('access_token', fb_conn.access_token)
            msgs_data = _fb_graph_get(
                f'/{raw_id}/messages', page_token,
                fields='id,message,from,created_time')
            for m in reversed(msgs_data.get('data', [])):
                messages.append({
                    'id': m['id'], 'thread_id': thread_id,
                    'body': m.get('message', ''),
                    'from_me': str(m.get('from', {}).get('id', '')) == str(page.get('id', '')),
                    'sent_at': m.get('created_time', ''), 'read': True,
                })
            return _json_response({
                'id': thread_id,
                'platform': 'facebook',
                'participant_name': 'Conversation',
                'messages': messages,
            })

        return _json_response(error='Thread not found', status=404)

    @http.route('/api/social_connect/inbox/send', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def send_message(self):
        """
        WhatsApp: POST to Graph API /messages  (WhatsApp Business Cloud)
        Facebook Messenger: POST to /{page-id}/messages (Graph API)
        LinkedIn: POST to /conversations (LinkedIn Messaging API)
        """
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()

        form      = request.httprequest.form
        thread_id = form.get('thread_id', '')
        body      = form.get('body', '')
        platform  = form.get('platform', '')
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}

        msg_id  = None
        sent_at = datetime.utcnow().isoformat() + 'Z'

        if platform == 'whatsapp':
            wa_conn = conns.get('whatsapp')
            phone = wa_conn.handle if wa_conn else profile.user_id.partner_id.phone
            raw_id = thread_id.split('_', 1)[-1]
            thread = request.env['sc.inbox.thread'].sudo().browse(int(raw_id))
            # Send via WhatsApp Business Cloud API
            from odoo.addons.social_connect_v2.models.models import WA_PHONE_NUMBER_ID, WA_ACCESS_TOKEN
            resp = requests.post(
                f'{GRAPH_BASE}/{WA_PHONE_NUMBER_ID}/messages',
                headers={'Authorization': f'Bearer {WA_ACCESS_TOKEN}',
                         'Content-Type': 'application/json'},
                json={
                    'messaging_product': 'whatsapp',
                    'to': thread.participant_phone,
                    'type': 'text',
                    'text': {'body': body},
                },
            ).json()
            msg_id = resp.get('messages', [{}])[0].get('id')
            # Store in Odoo
            msg = request.env['sc.inbox.message'].sudo().create({
                'thread_id': thread.id,
                'body': body,
                'from_me': True,
                'wa_message_id': msg_id,
            })

        elif platform == 'facebook' and 'facebook' in conns:
            fb_conn = conns['facebook']
            pages   = _fb_graph_get('/me/accounts', fb_conn.access_token)
            page    = pages.get('data', [{}])[0]
            page_token = page.get('access_token', fb_conn.access_token)
            # Extract recipient from thread (need to look up via conversation participants)
            raw_id = thread_id[3:]
            parts = _fb_graph_get(f'/{raw_id}', page_token, fields='participants')
            parts_data = parts.get('participants', {}).get('data', [])
            recipient = next(
                (p['id'] for p in parts_data if str(p['id']) != str(page.get('id', ''))),
                None)
            if recipient:
                resp = _fb_graph_post(
                    f"/{page['id']}/messages", page_token,
                    body={'recipient': {'id': recipient}, 'message': {'text': body}},
                )
                msg_id = resp.get('message_id')

        elif platform == 'linkedin' and 'linkedin' in conns:
            li_conn    = conns['linkedin']
            person_urn = li_conn.extra_data.get('person_urn', '')
            raw_id     = thread_id[3:]
            conv_urn   = f'urn:li:fs_conversation:{raw_id}'
            _linkedin_post('/conversations', li_conn.access_token, body={
                'eventCreate': {
                    'eventContent': {
                        'com.linkedin.voyager.messaging.event.MessageEvent': {
                            'attributedBody': {'text': body, 'attributes': []},
                            'messageBodyRenderFormat': 'UNFORMATTED',
                        }
                    },
                    'conversationUrn': conv_urn,
                }
            })
            msg_id = f'li_sent_{datetime.utcnow().timestamp()}'

        return _json_response({
            'id':        msg_id or 'sent',
            'thread_id': thread_id,
            'body':      body,
            'from_me':   True,
            'sent_at':   sent_at,
            'read':      False,
        })

    # ══════════════════════════════════════════════════════════════════════════
    # CONTACTS
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/contacts', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def get_contacts(self):
        """
        Merge contacts from LinkedIn connections + Facebook friends.
        De-duplicate by email/phone using res.partner as the canonical store.
        """
        if request.httprequest.method == 'OPTIONS':
            return _cors_options()

        args   = request.httprequest.args
        search = args.get('search', '').strip().lower()
        limit  = int(args.get('limit', 50))
        _, profile = _get_user_and_profile()
        conns = {c.platform: c for c in
                 request.env['sc.platform.connection'].sudo().search(
                     [('profile_id', '=', profile.id)])}

        # Map: name → {contact dict}
        merged = {}

        # ── LinkedIn connections ──────────────────────────────────────────
        if 'linkedin' in conns:
            li_conn = conns['linkedin']
            li_data = _linkedin_get('/connections', li_conn.access_token,
                params={'q': 'viewer', 'count': 200, 'start': 0})
            for person in li_data.get('elements', []):
                name = f'{person.get("firstName", {}).get("localized", {}).get("en_US", "")} ' \
                       f'{person.get("lastName", {}).get("localized", {}).get("en_US", "")}'.strip()
                if not name:
                    continue
                key = name.lower()
                merged.setdefault(key, {
                    'id':        f'li_{person.get("id", key)}',
                    'name':      name,
                    'platforms': [],
                    'company':   None, 'job_title': None,
                    'email':     None, 'phone': None,
                })
                if 'linkedin' not in merged[key]['platforms']:
                    merged[key]['platforms'].append('linkedin')
                positions = person.get('positions', {}).get('values', [])
                if positions:
                    pos = positions[0]
                    merged[key]['company']   = pos.get('company', {}).get('name')
                    merged[key]['job_title'] = pos.get('title')

        # ── Facebook friends ──────────────────────────────────────────────
        if 'facebook' in conns:
            fb_conn = conns['facebook']
            fb_data = _fb_graph_get('/me/friends', fb_conn.access_token,
                fields='id,name,picture.type(small)')
            for friend in fb_data.get('data', []):
                name = friend.get('name', '')
                if not name:
                    continue
                key = name.lower()
                merged.setdefault(key, {
                    'id':        f'fb_{friend["id"]}',
                    'name':      name,
                    'avatar_url': friend.get('picture', {}).get('data', {}).get('url'),
                    'platforms': [],
                    'company': None, 'job_title': None,
                    'email': None, 'phone': None,
                })
                if 'facebook' not in merged[key]['platforms']:
                    merged[key]['platforms'].append('facebook')

        contacts = list(merged.values())

        # Filter by search
        if search:
            contacts = [c for c in contacts
                        if search in c['name'].lower()
                        or (c.get('company') and search in c['company'].lower())]

        contacts.sort(key=lambda c: c['name'])
        return _json_response(contacts[:limit])

    # ══════════════════════════════════════════════════════════════════════════
    # WHATSAPP WEBHOOK (Meta push notifications)
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/whatsapp/webhook', type='http',
                auth='none', methods=['GET'], csrf=False)
    def whatsapp_webhook_verify(self):
        """
        Meta calls this GET endpoint to verify the webhook URL.
        Set WEBHOOK_VERIFY_TOKEN in AppConfig and in the Meta dashboard.
        """
        from odoo.addons.social_connect_v2.models.models import WA_WEBHOOK_TOKEN
        args        = request.httprequest.args
        mode        = args.get('hub.mode')
        token       = args.get('hub.verify_token')
        challenge   = args.get('hub.challenge')

        if mode == 'subscribe' and token == WA_WEBHOOK_TOKEN:
            return Response(challenge, status=200, mimetype='text/plain')
        return Response('Forbidden', status=403)

    @http.route('/api/social_connect/whatsapp/webhook', type='http',
                auth='none', methods=['POST'], csrf=False)
    def whatsapp_webhook_receive(self):
        """
        Meta sends incoming WhatsApp messages here.
        We parse the payload and store in sc.inbox.thread / sc.inbox.message.
        """
        payload = json.loads(request.httprequest.data or '{}')
        for entry in payload.get('entry', []):
            for change in entry.get('changes', []):
                value = change.get('value', {})
                for msg in value.get('messages', []):
                    from_phone = msg.get('from', '')
                    wa_msg_id  = msg.get('id', '')
                    body       = msg.get('text', {}).get('body', '')
                    timestamp  = int(msg.get('timestamp', 0))
                    sent_at    = datetime.utcfromtimestamp(timestamp)

                    # Find sc.user.profile by phone number
                    conn = request.env['sc.platform.connection'].sudo().search([
                        ('platform', '=', 'whatsapp'),
                    ], limit=50)
                    # Find the Odoo user whose WA number this message is for
                    # (the 'to' number matches the business phone number ID)
                    profile = conn[0].profile_id if conn else None

                    if not profile:
                        continue

                    # Find or create thread
                    thread = request.env['sc.inbox.thread'].sudo().search([
                        ('profile_id',       '=', profile.id),
                        ('platform',         '=', 'whatsapp'),
                        ('participant_phone', '=', from_phone),
                    ], limit=1)
                    if not thread:
                        # Look up contact name if possible
                        contacts = value.get('contacts', [])
                        contact_name = next(
                            (c.get('profile', {}).get('name', from_phone)
                             for c in contacts if c.get('wa_id') == from_phone),
                            from_phone,
                        )
                        thread = request.env['sc.inbox.thread'].sudo().create({
                            'profile_id':        profile.id,
                            'platform':          'whatsapp',
                            'participant_name':  contact_name,
                            'participant_phone': from_phone,
                        })

                    # Store message (avoid duplicates)
                    existing = request.env['sc.inbox.message'].sudo().search([
                        ('wa_message_id', '=', wa_msg_id)
                    ], limit=1)
                    if not existing:
                        request.env['sc.inbox.message'].sudo().create({
                            'thread_id':    thread.id,
                            'body':         body,
                            'from_me':      False,
                            'wa_message_id': wa_msg_id,
                            'sent_at':      sent_at,
                        })
                        thread.sudo().write({'last_message_at': sent_at})

        return Response('OK', status=200)

    # ══════════════════════════════════════════════════════════════════════════
    # ADMIN + MEDIA (unchanged from v1)
    # ══════════════════════════════════════════════════════════════════════════

    @http.route('/api/social_connect/users', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def list_users(self):
        if not request.env.user.has_group('base.group_system'):
            return _json_response(error='Admin access required', status=403)
        offset   = int(request.httprequest.args.get('offset', 0))
        limit    = int(request.httprequest.args.get('limit', 20))
        profiles = request.env['sc.user.profile'].sudo().search([], offset=offset, limit=limit)
        return _json_response([_user_dict(p.user_id, p) for p in profiles])

    @http.route('/api/social_connect/user/<int:user_id>', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def user_detail(self, user_id):
        if not request.env.user.has_group('base.group_system'):
            return _json_response(error='Admin access required', status=403)
        user = request.env['res.users'].sudo().browse(user_id)
        if not user.exists():
            return _json_response(error='User not found', status=404)
        profile = user.partner_id.get_or_create_sc_profile(user)
        return _json_response(_user_dict(user, profile, full=True))

    @http.route('/api/social_connect/media/upload', type='http', auth='user',
                methods=['POST', 'OPTIONS'], csrf=False)
    def upload_media(self):
        user, profile = _get_user_and_profile()
        files     = request.httprequest.files
        form      = request.httprequest.form
        is_secret = form.get('is_secret', 'false').lower() == 'true'
        media_type = form.get('media_type', 'image')
        if 'file' not in files:
            return _json_response(error='No file uploaded', status=422)
        upload = files['file']
        raw    = upload.read()
        b64    = base64.b64encode(raw).decode()
        attachment = request.env['ir.attachment'].sudo().create({
            'name': upload.filename, 'datas': b64,
            'mimetype': upload.mimetype,
            'res_model': 'sc.user.profile', 'res_id': profile.id,
        })
        media_item = request.env['sc.media.item'].sudo().create({
            'profile_id': profile.id, 'media_type': media_type,
            'is_secret': is_secret, 'file_name': upload.filename,
            'file_size': len(raw), 'attachment_id': attachment.id,
            'remote_url': f'/web/content/{attachment.id}?download=true',
        })
        return _json_response({
            'id': media_item.id,
            'remote_url': media_item.remote_url,
            'is_secret': is_secret,
        })

    @http.route('/api/social_connect/media/list', type='http', auth='user',
                methods=['GET', 'OPTIONS'], csrf=False)
    def list_media(self):
        user      = request.env.user
        is_admin  = user.has_group('base.group_system')
        owner_id  = request.httprequest.args.get('user_id')
        secret_only = request.httprequest.args.get('secret_only', 'false').lower() == 'true'
        domain = []
        if owner_id and is_admin:
            target  = request.env['res.users'].sudo().browse(int(owner_id))
            profile = target.partner_id.sc_profile_id[:1]
            if profile:
                domain.append(('profile_id', '=', profile.id))
        else:
            _, profile = _get_user_and_profile()
            domain.append(('profile_id', '=', profile.id))
        if secret_only:
            domain.append(('is_secret', '=', True))
        items = request.env['sc.media.item'].sudo().search(domain)
        return _json_response([i.api_dict() for i in items])


# ─── Internal API helpers ─────────────────────────────────────────────────────

def _fb_graph_get(path, token, fields=None, params=None):
    p = {'access_token': token}
    if fields:
        p['fields'] = fields
    if params:
        p.update(params)
    resp = requests.get(f'{GRAPH_BASE}{path}', params=p, timeout=15)
    return resp.json() if resp.ok else {}


def _fb_graph_post(path, token, body=None):
    resp = requests.post(
        f'{GRAPH_BASE}{path}',
        params={'access_token': token},
        json=body or {},
        timeout=15,
    )
    return resp.json() if resp.ok else {}


def _exchange_fb_long_lived_token(short_token):
    """Exchange a short-lived Facebook token for a long-lived one (60 days)."""
    from odoo.addons.social_connect_v2.models.models import FB_APP_ID, FB_APP_SECRET
    resp = requests.get(f'{GRAPH_BASE}/oauth/access_token', params={
        'grant_type':        'fb_exchange_token',
        'client_id':         FB_APP_ID,
        'client_secret':     FB_APP_SECRET,
        'fb_exchange_token': short_token,
    }, timeout=15).json()
    return resp.get('access_token'), resp.get('expires_in', 5183944)


def _linkedin_get(path, token, fields=None, params=None):
    headers = {'Authorization': f'Bearer {token}', 'X-Restli-Protocol-Version': '2.0.0'}
    if fields:
        headers['fields'] = fields
    resp = requests.get(f'{LINKEDIN_BASE}{path}', headers=headers,
                        params=params or {}, timeout=15)
    return resp.json() if resp.ok else {}


def _linkedin_post(path, token, body=None):
    headers = {
        'Authorization': f'Bearer {token}',
        'Content-Type':  'application/json',
        'X-Restli-Protocol-Version': '2.0.0',
    }
    resp = requests.post(f'{LINKEDIN_BASE}{path}', headers=headers,
                         json=body or {}, timeout=15)
    return resp.json() if resp.ok else {}


def _upsert_platform_connection(profile, platform, token, handle,
                                display_name, avatar_url=None, expires_in=None, extra=None):
    conn = request.env['sc.platform.connection'].sudo().search([
        ('profile_id', '=', profile.id),
        ('platform',   '=', platform),
    ], limit=1)
    vals = {
        'profile_id':    profile.id,
        'platform':      platform,
        'access_token':  token,
        'handle':        handle,
        'display_name':  display_name,
        'avatar_url':    avatar_url,
        'extra_data':    json.dumps(extra) if extra else '{}',
    }
    if expires_in:
        vals['token_expires_at'] = datetime.utcnow() + timedelta(seconds=expires_in)
    if conn:
        conn.write(vals)
    else:
        request.env['sc.platform.connection'].sudo().create(vals)


def _should_include(platform, filter_str):
    return filter_str == 'all' or platform in filter_str.split(',')


def _ms_to_iso(ms):
    """Convert millisecond timestamp to ISO 8601 string."""
    if not ms:
        return ''
    return datetime.utcfromtimestamp(ms / 1000).isoformat() + 'Z'


def _thread_dict(t):
    return {
        'id':                 f'wa_{t.id}',
        'platform':           'whatsapp',
        'participant_name':   t.participant_name,
        'participant_avatar': None,
        'participant_handle': t.participant_phone,
        'last_message':       t.last_message,
        'last_message_at':    t.last_message_at.isoformat() if t.last_message_at else None,
        'unread_count':       t.unread_count,
        'is_group':           False,
    }


def _user_dict(user, profile, full=False):
    partner = user.partner_id
    result = {
        'id':           user.id,
        'name':         user.name,
        'email':        user.email or '',
        'phone':        partner.phone or '',
        'avatar_url':   f'/web/image/res.partner/{partner.id}/image_128'
                        if partner.image_128 else None,
        'is_admin':     user.has_group('base.group_system'),
        'created_at':   user.create_date.isoformat() if user.create_date else None,
        'country':      partner.country_id.name if partner.country_id else None,
        'city':         partner.city or None,
        'media_count':  profile.media_count,
        'secret_count': profile.secret_count,
    }
    return result