-- =====================================================
-- DEAD CHANNEL — Seed Data
-- Run AFTER schema.sql in Supabase Dashboard -> SQL Editor
-- Safe to run more than once (idempotent).
-- =====================================================

-- =====================================================
-- PART A: REQUIRED APP CONFIGURATION (Safe for Production)
-- =====================================================
insert into public.channels (channel_num, slug, title, description, genre, default_tag, sort_order)
values
  ('CH 01', 'news-24', 'News 24', 'Breaking news about your life!', 'news', 'BREAKING NEWS', 1),
  ('CH 02', 'late-night-roast', 'Late Night Roast', 'Your weekend texts, live on stage.', 'entertainment', 'MONOLOGUE', 2),
  ('CH 03', 'chai-chronicles', 'Chai Chronicles', '24/7 kitchen drama and snacks.', 'entertainment', 'COOKING SPECIAL', 3),
  ('CH 04', 'sports-desk', 'Sports Desk', 'Play-by-play hype for everyday chaos.', 'sports', 'LIVE MATCH', 4),
  ('CH 05', 'movie-trailers', 'Movie Trailers', 'Your life. Cinematic.', 'movie', 'OFFICIAL TRAILER', 5)
on conflict (slug) do nothing;

-- =====================================================
-- PART B: DEMO / DEV ONLY — REMOVE OR SKIP IN PRODUCTION
-- Contains sample public broadcasts, open-invite demo squads
-- (CHAI-24, RETRO-99), and sample award ceremonies.
-- Before production launch, skip Part B or set open_invite = false.
-- =====================================================

-- 2. Demo Public Broadcasts
insert into public.broadcasts (
  id,
  channel_id,
  genre,
  vibe,
  story_prompt,
  title,
  tag,
  headline,
  thumbnail_url,
  duration_sec,
  status,
  visibility,
  is_featured
)
values
  (
    '11111111-1111-4111-8111-111111111101',
    (select id from public.channels where slug = 'news-24'),
    'news',
    'Funny',
    'Third iced chai ordered before noon during monsoon rain.',
    'News 24',
    'BREAKING NEWS',
    'Aryan ne aaj teesri chai pi.',
    'https://lh3.googleusercontent.com/aida/ALJJyrCGC-L1UCWCp3IbbXg_XJMXgxYda2zIZqFr0delslo8Ecph2NEKio4nT0PchJanQjbbj7ptkXUFppWM3NOY8bLmILbHWDjvU9LSSlxrfdetyu2NQqwqHbK-lLf9uQFEiGEydxTLFs_9bzOyUkkGxXD6hvjVOmAVqVPqL2MM2ZxJdRKaN9e2qeMrhrIMq1eX7SzKpE_HAUZ3EQR_9GEciXN4Rorix1JGRupVfpx578wsZnjJpFE1KunCRPs',
    102,
    'ready',
    'public',
    true
  ),
  (
    '11111111-1111-4111-8111-111111111102',
    (select id from public.channels where slug = 'late-night-roast'),
    'entertainment',
    'Sarcastic',
    'Friends replying "on my way" at 11 PM and showing up at midnight.',
    'Late Night Roast',
    'MONOLOGUE',
    'Squad agrees: 11 PM "on my way" means midnight.',
    'https://lh3.googleusercontent.com/aida/ALJJyrBD0wmxDAAJz-dzE7JPl_Ohui9l5qVgQUJdUAQcCr_0IGjsRSUX-2g352qAbT8njGjfGi83PcGv1Ux2rIo6RFXcCu5nH7Yq32xHmKZbvOm5aWmfJ9bHvtYBRnlkZ1zxRGBybsLPX0lA3JEGXcqrcrN28mTEMh_gDyVGMTR-wtFGExamd19dYBeRO0evVTwXqITGfTfKSCY-O6HIvzgK10Ig04HLlICvX5w1XWbczjnq8v7wV99Zh8WTtOEup80',
    138,
    'ready',
    'public',
    true
  ),
  (
    '11111111-1111-4111-8111-111111111103',
    (select id from public.channels where slug = 'chai-chronicles'),
    'entertainment',
    'Funny',
    'Attempting midnight Maggi without burning the pan.',
    'Chai Chronicles',
    'COOKING SPECIAL',
    'Chef attempts midnight Maggi without burning the pan.',
    'https://lh3.googleusercontent.com/aida/ALJJyrDiJ9n6373Aa8Fp7PulvBUt7aJ5EVCa1aYnoSLLHHnydlRMNKsAugr_UkOp0g1mFoZ97ZTnEO3hmC_uLaT9UV8ZrzATpS7EmMZdPfnPPd3Vj7sR1PoZD9djl42EpGMKmpag2y6RxyaPHH3CLhCdT5wmdLxNMF2cOiaOM-NUUNAbf0oyKlDRv_u2MNpY1DWafcqEeG-tybbjq_92RF0XsaL5R2MHVf-JXfGYxcFwa-BcG4Pp8v0DUWc0gpo43bLo',
    95,
    'ready',
    'public',
    true
  ),
  (
    '11111111-1111-4111-8111-111111111104',
    (select id from public.channels where slug = 'movie-trailers'),
    'movie',
    'Dramatic',
    'Submitting an assignment 47 seconds before the midnight deadline.',
    'The Late Assignment (Official Trailer)',
    'OFFICIAL TRAILER',
    'One laptop. 3% battery. 47 seconds left before midnight.',
    'https://lh3.googleusercontent.com/aida/ALJJyrAQQERcB9VCaOs3XGVhHNzVNrqSfdamkH4D1s7HBEwjl9AaLw-2NqI0bo6s8zt7uor7E_Hq-UkL2ycir-7ZgD0iA9mMwx9fB-AEya2GinaUvy-hXioDxUS8aO_Cf4pxsJQIJHqf8Jc3xw3xjIaq4Iyi0G-bMONKkyIPE5UP7elYDp8Ew4LorqyepeBh43ouGQYCQjYCdHLT18vMI7d6rgphwzUILXcvfYwg_BFEPwuMElsZBkDTFbSigO7D2Vk',
    72,
    'ready',
    'public',
    true
  )
on conflict (id) do nothing;

-- 3. Demo Open-Invite Squads (matching Squad join chips: CHAI-24 & RETRO-99)
insert into public.squads (id, name, cover_url, invite_code, open_invite, default_channel_id, active_broadcast_id, is_live)
values
  (
    '22222222-2222-4222-8222-222222222201',
    'Chai & Chaos',
    'https://lh3.googleusercontent.com/aida/ALJJyrD0CVJQ0M09TXLQXabsZzvrfTTx52WzXqeHVtV37MV0cQfyHxdKES-pIRUXX1vtDNWXZjCnOIgP8IHTnfd61TgEGhv1PCc_NURaX4-n9wXgQxldPJCTY2TarZEQ5HTdL-_aDB-IyYydmSgmmqdFY07elkQbcvaQt5CXl28PbMs8PwGRt4dc2M9-zzwgsr2mUa-4A85Eq697ZzAes2CXnZHjC1fwfKIrzA5778QM6c0EgcviMk93D3my0A',
    'CHAI-24',
    true,
    (select id from public.channels where slug = 'news-24'),
    '11111111-1111-4111-8111-111111111101',
    true
  ),
  (
    '22222222-2222-4222-8222-222222222202',
    'Midnight Cinema',
    'https://lh3.googleusercontent.com/aida/ALJJyrBg1MDos8SK7yPZeF0MN-0ZLjBa4w8NpJmNdjMwOiwogaQ3rMIbqrVh08MBuUIKDSQ92yxVsBQCkRKAUbg-2kWZJMNS96AQH5_VHN30Ue7oVx6RmWCJIJ9P0AU8zTCoTLLZT8rJ9wQ-rGE4r2VnzBnWTY5aQo_HuqqQuGcdXWhjvqfP9bo_id4kfvYPJXxCg-VO-tY1BLEG-pnbI8aySVtfLUXsSF8Cs3OOFFIMGvspElzlPq-3Wgo_k1eo2N8',
    'RETRO-99',
    true,
    (select id from public.channels where slug = 'movie-trailers'),
    '11111111-1111-4111-8111-111111111104',
    false
  )
on conflict (invite_code) do nothing;

-- 4. Demo Per-Squad Ceremony & Categories
insert into public.award_ceremonies (
  id,
  squad_id,
  ceremony_number,
  title,
  subtitle,
  status,
  winner_name,
  winner_category
)
values
  (
    '33333333-3333-4333-8333-333333333301',
    '22222222-2222-4222-8222-222222222201',
    14,
    'SQUAD AWARDS',
    'Chai & Chaos Season Finale · Voting closes at midnight',
    'live',
    'Zoya Khan',
    'Main Character Energy'
  ),
  (
    '33333333-3333-4333-8333-333333333302',
    '22222222-2222-4222-8222-222222222202',
    1,
    'SQUAD AWARDS',
    'Midnight Cinema Premiere · Voting closes at midnight',
    'live',
    null,
    null
  )
on conflict (id) do nothing;

insert into public.award_categories (id, ceremony_id, slug, title, quip, sort_order)
values
  ('44444444-4444-4444-8444-444444444401', '33333333-3333-4333-8333-333333333301', 'procrastinator', 'Biggest Procrastinator', '"Left 14 unread messages and still said ''almost there.''"', 1),
  ('44444444-4444-4444-8444-444444444402', '33333333-3333-4333-8333-333333333301', 'dramatic', 'Most Dramatic Friend', '"Turned a 10-minute rain delay into a three-act tragedy."', 2),
  ('44444444-4444-4444-8444-444444444403', '33333333-3333-4333-8333-333333333301', 'comedian', 'Group Comedian', '"Carries the entire squad chat with 2 AM voice notes."', 3),
  ('44444444-4444-4444-8444-444444444404', '33333333-3333-4333-8333-333333333301', 'mainchar', 'Main Character Energy', '"Walks into the cafe like a 90s sitcom theme song is playing."', 4),
  ('44444444-4444-4444-8444-444444444405', '33333333-3333-4333-8333-333333333302', 'procrastinator', 'Biggest Procrastinator', '"Left 14 unread messages and still said ''almost there.''"', 1),
  ('44444444-4444-4444-8444-444444444406', '33333333-3333-4333-8333-333333333302', 'dramatic', 'Most Dramatic Friend', '"Turned a 10-minute rain delay into a three-act tragedy."', 2),
  ('44444444-4444-4444-8444-444444444407', '33333333-3333-4333-8333-333333333302', 'comedian', 'Group Comedian', '"Carries the entire squad chat with 2 AM voice notes."', 3),
  ('44444444-4444-4444-8444-444444444408', '33333333-3333-4333-8333-333333333302', 'mainchar', 'Main Character Energy', '"Walks into the cafe like a 90s sitcom theme song is playing."', 4)
on conflict (ceremony_id, slug) do nothing;
