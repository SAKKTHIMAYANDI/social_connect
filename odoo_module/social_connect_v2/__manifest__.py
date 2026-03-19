{
    'name': 'Social Connect V2',
    'version': '18.0.2.0.0',
    'category': 'Social',
    'summary': 'Unified social hub: Facebook, Instagram, WhatsApp, LinkedIn',
    'description': '''
Social Connect V2 – Odoo 18 Module
===================================
Features:
  • OAuth2 token storage per platform (Facebook, Instagram, WhatsApp, LinkedIn)
  • Unified feed: pulls posts from all connected platforms
  • Unified inbox: WhatsApp messages (webhook), Messenger, LinkedIn DMs
  • Unified contacts: merged cross-platform, de-duplicated
  • Media vault: normal + encrypted secret media metadata
  • Admin dashboard: full user detail, connections, inbox threads
  • REST API for all Flutter mobile operations
    ''',
    'author': 'Sakkthi',
    'depends': ['base', 'web', 'mail'],
    'data': [
        'security/ir.model.access.csv',
        'views/sc_user_profile_views.xml',
        'views/sc_media_item_views.xml',
    ],
    'installable': True,
    'application': True,
    'license': 'LGPL-3',
}