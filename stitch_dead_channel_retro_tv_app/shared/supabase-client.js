(function (global) {
  'use strict';

  var ROUTES = {
    welcome: '../onboarding_1_welcome/code.html',
    signup: '../onboarding_2_profile_setup/code.html',
    interests: '../onboarding_3_interests/code.html',
    friends: '../onboarding_4_add_friends/code.html',
    ready: '../onboarding_5_start_watching/code.html',
    login: '../dead_channel_login/code.html',
    tv: '../dead_channel_tv/code.html',
    createBroadcast: '../dead_channel_create_your_broadcast/code.html',
    squad: '../dead_channel_squad/code.html',
    squadChat: '../dead_channel_squad_chat/code.html',
    createGroup: '../dead_channel_create_group/code.html',
    awards: '../dead_channel_awards/code.html',
    saved: '../dead_channel_saved/code.html',
    profile: '../dead_channel_profile/code.html',
  };

  var _client = null;

  function getConfig() {
    return global.DEAD_CHANNEL_CONFIG || {};
  }

  function isConfigured() {
    var cfg = getConfig();
    var url = (cfg.SUPABASE_URL || '').trim();
    var key = (cfg.SUPABASE_ANON_KEY || '').trim();
    return Boolean(
      url &&
      key &&
      url.indexOf('your-project-ref') === -1 &&
      key.indexOf('your-supabase-anon') === -1
    );
  }

  function getClient() {
    if (_client) return _client;
    if (!global.supabase || typeof global.supabase.createClient !== 'function') {
      console.warn('[DEAD CHANNEL] @supabase/supabase-js@2 is not loaded.');
      return null;
    }
    if (!isConfigured()) {
      console.warn('[DEAD CHANNEL] Supabase URL/Anon key placeholders are still set in shared/config.js.');
      return null;
    }
    var cfg = getConfig();
    _client = global.supabase.createClient(cfg.SUPABASE_URL.trim(), cfg.SUPABASE_ANON_KEY.trim(), {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true,
      },
    });
    return _client;
  }

  async function getSession() {
    var client = getClient();
    if (!client) return null;
    var res = await client.auth.getSession();
    if (res.error) {
      console.error('[DEAD CHANNEL] getSession error:', res.error.message);
      return null;
    }
    return res.data.session || null;
  }

  async function getUser() {
    var session = await getSession();
    return session ? session.user : null;
  }

  async function getCurrentProfile() {
    var client = getClient();
    var user = await getUser();
    if (!client || !user) return null;
    var res = await client
      .from('profiles')
      .select('*')
      .eq('id', user.id)
      .maybeSingle();
    if (res.error) {
      console.error('[DEAD CHANNEL] getCurrentProfile error:', res.error.message);
      return null;
    }
    return res.data || null;
  }

  async function touchLastSeen() {
    var client = getClient();
    var user = await getUser();
    if (!client || !user) return;
    await client
      .from('profiles')
      .update({ last_seen_at: new Date().toISOString() })
      .eq('id', user.id);
  }

  function hydrateHeader(profile) {
    if (!profile) return;
    var avatarBox = document.querySelector('header [data-component-id="avatar-image"]');
    if (!avatarBox) return;
    var img = avatarBox.querySelector('img');
    if (profile.avatar_url && img) {
      img.src = profile.avatar_url;
      img.alt = (profile.full_name || profile.username || 'User') + ' avatar';
    }
    if (profile.full_name || profile.username) {
      avatarBox.setAttribute('aria-label', (profile.full_name || profile.username) + ' profile');
    }
  }

  async function requireAuth(options) {
    var opts = options || {};
    if (!isConfigured()) {
      return { configured: false, session: null, user: null, profile: null };
    }
    var session = await getSession();
    if (!session) {
      if (opts.redirect !== false) {
        global.location.href = ROUTES.login;
      }
      return { configured: true, session: null, user: null, profile: null };
    }
    var profile = await getCurrentProfile();
    hydrateHeader(profile);
    touchLastSeen().catch(function () {});
    if (opts.requireOnboarding && (!profile || !profile.onboarding_completed)) {
      if (!profile || !Array.isArray(profile.interests) || profile.interests.length < 3) {
        global.location.href = ROUTES.interests;
      } else {
        global.location.href = ROUTES.ready;
      }
      return { configured: true, session: session, user: session.user, profile: profile, redirected: true };
    }
    return { configured: true, session: session, user: session.user, profile: profile, redirected: false };
  }

  async function redirectIfAuthenticated() {
    if (!isConfigured()) return null;
    var session = await getSession();
    if (!session) return null;
    var profile = await getCurrentProfile();
    if (profile && profile.onboarding_completed) {
      global.location.href = ROUTES.tv;
    } else {
      global.location.href = ROUTES.interests;
    }
    return session;
  }

  async function signOut() {
    var client = getClient();
    if (client) {
      await client.auth.signOut();
    }
    global.location.href = ROUTES.login;
  }

  function showToast(message, isError) {
    var existing = document.getElementById('dc-status-toast');
    if (existing) existing.remove();
    var toast = document.createElement('div');
    toast.id = 'dc-status-toast';
    toast.setAttribute('role', 'status');
    toast.className =
      'fixed bottom-20 left-1/2 -translate-x-1/2 z-50 max-w-[390px] w-[calc(100%-32px)] px-4 py-2.5 rounded-md border font-label text-label-sm shadow-lg ' +
      (isError
        ? 'bg-dark-error-container text-dark-on-error-container border-dark-error'
        : 'bg-dark-surface-container-high text-dark-on-surface border-amber-glow');
    toast.textContent = message;
    document.body.appendChild(toast);
    setTimeout(function () {
      if (toast.parentNode) toast.remove();
    }, 3500);
  }

  global.DeadChannelAuth = {
    ROUTES: ROUTES,
    getConfig: getConfig,
    isConfigured: isConfigured,
    getClient: getClient,
    getSession: getSession,
    getUser: getUser,
    getCurrentProfile: getCurrentProfile,
    touchLastSeen: touchLastSeen,
    hydrateHeader: hydrateHeader,
    requireAuth: requireAuth,
    redirectIfAuthenticated: redirectIfAuthenticated,
    signOut: signOut,
    showToast: showToast,
  };
})(window);
