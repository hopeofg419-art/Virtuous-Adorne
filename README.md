# Virtuous Adorne website

One folder, one website. Customers see the shop at `/`. The owner logs in at `/admin/`.

```
index.html        the shop (customers)
support.js        runs the shop page (do not edit)
img/              all product photos, logo, hero and portrait
admin/index.html  the owner page (login, add and manage products)
config.js         Supabase project URL and public key (filled in later)
vendor/           the Supabase browser library
supabase/         schema.sql, the database setup
vercel.json       keeps the admin page out of search engines
```

## Put the shop online (GitHub, then Vercel)

1. Unzip this folder on your computer.
2. On github.com create a **New repository** (any name, Public or Private).
3. Click **uploading an existing file**, drag in **everything inside** the unzipped folder (not the folder itself), wait for it to finish, then **Commit changes**.
4. On vercel.com choose **Add New -> Project**, pick that repository, set **Framework Preset** to **Other**, leave the build command empty, and press **Deploy**.
5. Your shop is live. The owner page is the same address with `/admin/` on the end.

The shop already works without Supabase. The admin page shows "Setup needed" until the steps below are done.

## One-time setup (about 15 minutes)

1. **Create the database.** Make a free project at https://supabase.com using the owner's own account (not anyone else's). Note the project's region and keep the database password somewhere safe.
2. **Run the setup SQL.** Open `supabase/schema.sql`. At the very bottom change `OWNER_EMAIL_HERE` to the owner's login email, **all lower case**. In Supabase open *SQL Editor -> New query*, paste the whole file, press *Run*. (If you forget to change the email, it stops with an error. That is on purpose.)
3. **Create the owner's login.** *Authentication -> Users -> Add user -> Create new user.* Type the same email and a strong password, and tick *Auto Confirm User*.
4. **Close sign-ups.** *Authentication -> Sign In / Providers* (or *Settings*): turn **off** "Allow new users to sign up". Now only the owner you created can log in.
5. **Connect the page.** *Project Settings -> API*. Copy the **Project URL** and the **anon / publishable key** into `config.js`. Never use the `service_role` key.
6. **Redeploy.** Commit the changed `config.js` to GitHub and Vercel redeploys by itself.

## Safety notes
* The anon key in `config.js` is meant to be public. The rules in `schema.sql` are the real lock.
* Prices live in the database and show in the browser. Always check the amount against your records before confirming an order.
* Do not link to `/admin/` from the shop.

## Files
* `supabase/schema.sql`: tables, owner list, access rules, photo storage.
* `admin/index.html`: the admin page.
* `config.js`: the project URL and public key.
* `vendor/`: the Supabase browser library (kept here so the page works without any outside script).
* `vercel.json`: stops search engines and caches from keeping the admin page.
