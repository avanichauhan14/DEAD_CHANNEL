(function (global) {
  'use strict';

  function db() {
    var client = global.DeadChannelAuth && global.DeadChannelAuth.getClient();
    if (!client) {
      throw new Error('Supabase client is not configured. Update shared/config.js.');
    }
    return client;
  }

  function cleanUsername(raw) {
    return String(raw || '').trim().replace(/^@+/, '').toLowerCase();
  }

  function isValidUsername(u) {
    return /^[a-zA-Z0-9_]{3,20}$/.test(cleanUsername(u));
  }

  // ---------------- Auth & Profile ----------------
  async function checkUsernameAvailable(username) {
    var cleaned = cleanUsername(username);
    if (!isValidUsername(cleaned)) return false;
    var res = await db().rpc('is_username_available', { u: cleaned });
    if (res.error) throw res.error;
    return Boolean(res.data);
  }

  async function signUp(params) {
    var client = db();
    var cleaned = cleanUsername(params.username);
    var redirectUrl = new URL('../dead_channel_login/code.html', global.location.href).href;
    var res = await client.auth.signUp({
      email: String(params.email || '').trim(),
      password: params.password,
      options: {
        emailRedirectTo: redirectUrl,
        data: {
          full_name: String(params.fullName || '').trim(),
          username: cleaned,
          city: String(params.city || '').trim(),
        },
      },
    });
    if (res.error) throw res.error;
    return res.data;
  }

  async function signIn(email, password) {
    var res = await db().auth.signInWithPassword({
      email: String(email || '').trim(),
      password: password,
    });
    if (res.error) throw res.error;
    return res.data;
  }

  async function resendConfirmation(email) {
    var redirectUrl = new URL('../dead_channel_login/code.html', global.location.href).href;
    var res = await db().auth.resend({
      type: 'signup',
      email: String(email || '').trim(),
      options: { emailRedirectTo: redirectUrl },
    });
    if (res.error) throw res.error;
    return res.data;
  }

  async function updateOwnProfile(patch) {
    var client = db();
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await client
      .from('profiles')
      .update(patch)
      .eq('id', user.id)
      .select('*')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function uploadAvatar(file) {
    var client = db();
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var ext = (file.name && file.name.split('.').pop()) || 'png';
    var path = user.id + '/avatar-' + Date.now() + '.' + ext.toLowerCase();
    var up = await client.storage.from('avatars').upload(path, file, {
      upsert: true,
      contentType: file.type || 'image/png',
    });
    if (up.error) throw up.error;
    var pub = client.storage.from('avatars').getPublicUrl(path);
    var avatarUrl = pub.data && pub.data.publicUrl;
    await updateOwnProfile({ avatar_url: avatarUrl });
    return avatarUrl;
  }

  // ---------------- Friends & Scoped Profiles ----------------
  async function searchProfiles(query) {
    var res = await db().rpc('search_public_profiles', { p_query: String(query || '').trim() });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function getVisibleProfiles(ids) {
    var unique = Array.from(new Set((ids || []).filter(Boolean)));
    if (unique.length === 0) return [];
    var res = await db().rpc('get_visible_profiles', { p_ids: unique });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function listFriendships() {
    var res = await db()
      .from('friendships')
      .select('*')
      .order('updated_at', { ascending: false });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function sendFriendRequest(targetUserId) {
    var client = db();
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await client
      .from('friendships')
      .insert({ requester_id: user.id, addressee_id: targetUserId, status: 'pending' })
      .select('*')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function respondFriendRequest(friendshipId, status) {
    var res = await db()
      .from('friendships')
      .update({ status: status })
      .eq('id', friendshipId)
      .select('*')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function removeFriendship(friendshipId) {
    var res = await db().from('friendships').delete().eq('id', friendshipId);
    if (res.error) throw res.error;
  }

  // ---------------- Channels & Broadcasts ----------------
  async function listChannels() {
    var res = await db().from('channels').select('*').order('sort_order', { ascending: true });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function listBroadcasts(limit) {
    var res = await db()
      .from('broadcasts')
      .select('*, channels(channel_num, slug, title, description)')
      .order('created_at', { ascending: false })
      .limit(limit || 30);
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function getBroadcastById(id) {
    var res = await db()
      .from('broadcasts')
      .select('*, channels(channel_num, slug, title, description)')
      .eq('id', id)
      .maybeSingle();
    if (res.error) throw res.error;
    return res.data || null;
  }

  async function createBroadcastRecord(payload) {
    var client = db();
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await client
      .from('broadcasts')
      .insert({
        creator_id: user.id,
        channel_id: payload.channelId || null,
        squad_id: payload.squadId || null,
        genre: payload.genre,
        vibe: payload.vibe || 'Funny',
        story_prompt: payload.storyPrompt,
        extra_details: payload.extraDetails || null,
        title: payload.title,
        tag: payload.tag || 'AI BROADCAST',
        headline: payload.headline,
        script_json: payload.scriptJson || {},
        thumbnail_url: payload.thumbnailUrl || null,
        status: payload.status || 'ready',
        visibility: payload.visibility || 'public',
      })
      .select('*, channels(channel_num, slug, title, description)')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function resolveBroadcastMediaUrl(broadcast) {
    if (!broadcast) return null;
    if (broadcast.video_path && global.DeadChannelAuth && global.DeadChannelAuth.isConfigured()) {
      var res = await db().storage.from('broadcasts').createSignedUrl(broadcast.video_path, 3600);
      if (!res.error && res.data && res.data.signedUrl) {
        return res.data.signedUrl;
      }
    }
    return broadcast.video_url || null;
  }

  // ---------------- Squads & Group TV ----------------
  async function listMySquads() {
    var res = await db()
      .from('squads')
      .select('*, squad_members(user_id, role, last_read_at)')
      .order('updated_at', { ascending: false });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function createSquad(params) {
    var res = await db().rpc('create_squad_with_members', {
      p_name: params.name,
      p_cover_url: params.coverUrl || null,
      p_default_channel_id: params.defaultChannelId || null,
      p_open_invite: params.openInvite !== false,
      p_member_ids: params.memberIds || [],
    });
    if (res.error) throw res.error;
    return res.data;
  }

  async function joinSquadByCode(code) {
    var res = await db().rpc('join_squad_by_code', { code: String(code || '').trim() });
    if (res.error) throw res.error;
    return res.data;
  }

  async function listSquadMembers(squadId) {
    var res = await db()
      .from('squad_members')
      .select('squad_id, user_id, role, last_read_at, joined_at')
      .eq('squad_id', squadId)
      .order('joined_at', { ascending: true });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function setSquadGroupTV(squadId, broadcastId, isLive) {
    var res = await db().rpc('set_squad_group_tv', {
      p_squad_id: squadId,
      p_broadcast_id: broadcastId || null,
      p_is_live: isLive !== false,
    });
    if (res.error) throw res.error;
    return Array.isArray(res.data) ? res.data[0] : res.data;
  }

  // ---------------- Messages (Squad Chat & 1-on-1 DMs) ----------------
  async function listSquadMessages(squadId, limit) {
    var res = await db()
      .from('messages')
      .select('*, broadcasts(id, title, tag, headline, thumbnail_url, video_path, video_url, duration_sec, channels(channel_num, title))')
      .eq('squad_id', squadId)
      .order('created_at', { ascending: true })
      .limit(limit || 60);
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function listDirectMessages(otherUserId, limit) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var filter =
      'and(sender_id.eq.' + user.id + ',recipient_id.eq.' + otherUserId + '),' +
      'and(sender_id.eq.' + otherUserId + ',recipient_id.eq.' + user.id + ')';
    var res = await db()
      .from('messages')
      .select('*, broadcasts(id, title, tag, headline, thumbnail_url, video_path, video_url, duration_sec, channels(channel_num, title))')
      .is('squad_id', null)
      .or(filter)
      .order('created_at', { ascending: true })
      .limit(limit || 60);
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function listAllAccessibleMessages(limit) {
    var res = await db()
      .from('messages')
      .select('*')
      .order('created_at', { ascending: false })
      .limit(limit || 100);
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function sendMessage(params) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var row = {
      sender_id: user.id,
      squad_id: params.squadId || null,
      recipient_id: params.recipientId || null,
      body: params.body ? String(params.body).trim() : null,
      shared_broadcast_id: params.sharedBroadcastId || null,
    };
    var res = await db().from('messages').insert(row).select('*').single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function markSquadRead(squadId) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) return;
    var res = await db()
      .from('squad_members')
      .update({ last_read_at: new Date().toISOString() })
      .eq('squad_id', squadId)
      .eq('user_id', user.id);
    if (res.error) throw res.error;
  }

  async function markDmRead(senderId) {
    var res = await db().rpc('mark_dm_read', { p_sender_id: senderId });
    if (res.error) throw res.error;
  }

  // ---------------- Per-Squad Awards ----------------
  async function ensureSquadCeremony(squadId) {
    var res = await db().rpc('ensure_squad_ceremony', { target_squad_id: squadId });
    if (res.error) throw res.error;
    return res.data;
  }

  async function getCeremonyDetails(ceremonyId) {
    var res = await db()
      .from('award_ceremonies')
      .select('*, award_categories(*, award_nominees(*))')
      .eq('id', ceremonyId)
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function getCeremonyTally(ceremonyId) {
    var res = await db().rpc('get_ceremony_tally', { p_ceremony_id: ceremonyId });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function castAwardVote(categoryId, nomineeId) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await db()
      .from('award_votes')
      .upsert(
        { category_id: categoryId, nominee_id: nomineeId, voter_id: user.id },
        { onConflict: 'category_id,voter_id' }
      )
      .select('*')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  // ---------------- Saved Tapes ----------------
  async function listSavedTapes() {
    var res = await db()
      .from('saved_tapes')
      .select('*, broadcasts(*, channels(channel_num, slug, title))')
      .order('created_at', { ascending: false });
    if (res.error) throw res.error;
    return res.data || [];
  }

  async function saveTape(broadcastId, category) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await db()
      .from('saved_tapes')
      .upsert(
        { user_id: user.id, broadcast_id: broadcastId, category: category || 'news' },
        { onConflict: 'user_id,broadcast_id' }
      )
      .select('*')
      .single();
    if (res.error) throw res.error;
    return res.data;
  }

  async function unsaveTape(broadcastId) {
    var user = await global.DeadChannelAuth.getUser();
    if (!user) throw new Error('Not signed in');
    var res = await db()
      .from('saved_tapes')
      .delete()
      .eq('user_id', user.id)
      .eq('broadcast_id', broadcastId);
    if (res.error) throw res.error;
  }

  // ---------------- Realtime Subscriptions ----------------
  function subscribeMessages(filterObj, onInsert) {
    var client = db();
    var chName = 'messages-' + (filterObj.squadId || filterObj.dmUserId || 'all') + '-' + Date.now();
    var opts = { event: 'INSERT', schema: 'public', table: 'messages' };
    if (filterObj.squadId) {
      opts.filter = 'squad_id=eq.' + filterObj.squadId;
    }
    return client
      .channel(chName)
      .on('postgres_changes', opts, function (payload) {
        if (onInsert) onInsert(payload.new);
      })
      .subscribe();
  }

  function subscribeSquadChanges(squadId, onUpdate) {
    var client = db();
    var opts = { event: 'UPDATE', schema: 'public', table: 'squads' };
    if (squadId) opts.filter = 'id=eq.' + squadId;
    return client
      .channel('squad-tv-' + (squadId || 'all'))
      .on('postgres_changes', opts, function (payload) {
        if (onUpdate) onUpdate(payload.new);
      })
      .subscribe();
  }

  function subscribeFriendships(onChange) {
    return db()
      .channel('friendships-live')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'friendships' }, function (payload) {
        if (onChange) onChange(payload);
      })
      .subscribe();
  }

  function subscribeAwardUpdates(ceremonyId, onSignal) {
    return db()
      .channel('awards:' + ceremonyId)
      .on('broadcast', { event: 'vote_updated' }, function (payload) {
        if (onSignal) onSignal(payload);
      })
      .subscribe();
  }

  async function broadcastAwardUpdate(channel) {
    if (!channel) return;
    await channel.send({
      type: 'broadcast',
      event: 'vote_updated',
      payload: { at: Date.now() },
    });
  }

  // ---------------- FastAPI AI Broadcasts ----------------
  function getAiApiUrl() {
    var cfg = (global.DeadChannelAuth && global.DeadChannelAuth.getConfig()) || {};
    return String(cfg.AI_API_URL || 'http://127.0.0.1:8000').replace(/\/+$/, '');
  }

  async function _aiFetch(path, options) {
    var session = global.DeadChannelAuth && (await global.DeadChannelAuth.getSession());
    if (!session || !session.access_token) {
      throw new Error('Please log in to generate AI broadcasts.');
    }
    var opts = options || {};
    var headers = Object.assign(
      {
        'Content-Type': 'application/json',
        Authorization: 'Bearer ' + session.access_token,
      },
      opts.headers || {}
    );
    var res = await fetch(getAiApiUrl() + path, {
      method: opts.method || 'GET',
      headers: headers,
      body: opts.body ? JSON.stringify(opts.body) : undefined,
    });
    var data = null;
    try {
      data = await res.json();
    } catch (e) {
      data = null;
    }
    if (!res.ok) {
      var msg = (data && (data.detail || data.error)) || ('AI server error (' + res.status + ')');
      throw new Error(msg);
    }
    return data;
  }

  async function generateAIBroadcast(payload) {
    return _aiFetch('/api/broadcasts/generate', {
      method: 'POST',
      body: {
        genre: payload.genre || 'news',
        story_prompt: payload.storyPrompt || payload.story_prompt,
        vibe: payload.vibe || 'Funny',
        extra_details: payload.extraDetails || payload.extra_details || null,
        squad_id: payload.squadId || payload.squad_id || null,
        visibility: payload.visibility || 'public',
      },
    });
  }

  async function getAIBroadcastStatus(broadcastId) {
    return _aiFetch('/api/broadcasts/' + encodeURIComponent(broadcastId), { method: 'GET' });
  }

  async function retryAIBroadcast(broadcastId) {
    return _aiFetch('/api/broadcasts/' + encodeURIComponent(broadcastId) + '/retry', {
      method: 'POST',
    });
  }

  async function generateAwardQuips(ceremonyId) {
    return _aiFetch('/api/awards/generate-quips', {
      method: 'POST',
      body: { ceremony_id: ceremonyId },
    });
  }

  global.DeadChannelAPI = {
    cleanUsername: cleanUsername,
    isValidUsername: isValidUsername,
    checkUsernameAvailable: checkUsernameAvailable,
    signUp: signUp,
    signIn: signIn,
    resendConfirmation: resendConfirmation,
    updateOwnProfile: updateOwnProfile,
    uploadAvatar: uploadAvatar,
    searchProfiles: searchProfiles,
    getVisibleProfiles: getVisibleProfiles,
    listFriendships: listFriendships,
    sendFriendRequest: sendFriendRequest,
    respondFriendRequest: respondFriendRequest,
    removeFriendship: removeFriendship,
    listChannels: listChannels,
    listBroadcasts: listBroadcasts,
    getBroadcastById: getBroadcastById,
    createBroadcastRecord: createBroadcastRecord,
    resolveBroadcastMediaUrl: resolveBroadcastMediaUrl,
    getAiApiUrl: getAiApiUrl,
    generateAIBroadcast: generateAIBroadcast,
    getAIBroadcastStatus: getAIBroadcastStatus,
    retryAIBroadcast: retryAIBroadcast,
    generateAwardQuips: generateAwardQuips,
    listMySquads: listMySquads,
    createSquad: createSquad,
    joinSquadByCode: joinSquadByCode,
    listSquadMembers: listSquadMembers,
    setSquadGroupTV: setSquadGroupTV,
    listSquadMessages: listSquadMessages,
    listDirectMessages: listDirectMessages,
    listAllAccessibleMessages: listAllAccessibleMessages,
    sendMessage: sendMessage,
    markSquadRead: markSquadRead,
    markDmRead: markDmRead,
    ensureSquadCeremony: ensureSquadCeremony,
    getCeremonyDetails: getCeremonyDetails,
    getCeremonyTally: getCeremonyTally,
    castAwardVote: castAwardVote,
    listSavedTapes: listSavedTapes,
    saveTape: saveTape,
    unsaveTape: unsaveTape,
    subscribeMessages: subscribeMessages,
    subscribeSquadChanges: subscribeSquadChanges,
    subscribeFriendships: subscribeFriendships,
    subscribeAwardUpdates: subscribeAwardUpdates,
    broadcastAwardUpdate: broadcastAwardUpdate,
  };
})(window);
