# Signup / Login App (HTML + Supabase)

Frontend in plain HTML/JS, backend on Supabase (Auth + Postgres).
Stores: full name, username, city, email, password (hashed by Supabase Auth).

## Setup

1. Create a project at [supabase.com](https://supabase.com).
2. Open **SQL Editor**, paste the contents of `schema.sql`, and click **Run**.
3. In `index.html`, set your Project URL and **anon/publishable** key
   (Supabase -> Settings -> API Keys).
4. Open `index.html` with VS Code **Live Server**.

## Security

- Only the anon/publishable key goes in the frontend.
- Never commit the `service_role` key or your database password.
- Row Level Security is enabled on `profiles`.
