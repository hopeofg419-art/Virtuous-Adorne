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

## What the owner sees at `/admin/`

* **Orders tab.** Every order and every custom request, newest first. Customers do not need to do anything extra: when they tap *Send on WhatsApp* (or *I've paid*), the same order is also saved here. Open one to see the customer, address, items, totals and, for custom requests, the reference photos. Call or WhatsApp the customer from the page, set the status (New, In progress, Paid, Delivered, Cancelled), and keep a private note.
* **Progress timeline.** Inside each order, a timeline shows when it was received and every time you changed its status (In progress, Paid, Delivered), with how long each step took. It is written by the database itself, so it cannot be edited by hand.
* **Amount received.** In an order, type what actually reached your Opay and tap *Save amount*. If you leave it empty, the order total is used.
* **Sales tab.** Pick Today, 7 days, 30 days, This month or All time to see: money received, number of paid orders and the average, orders waiting (new and in progress), orders delivered, average time from received to paid and to delivered, an order-progress board (tap a row to see those orders), sales per day, best-selling pieces and designs, and recent activity. A sale is an order marked Paid or Delivered, counted on the day you marked it paid.
* **Reviews tab.** On the shop page the reviews are one swipeable strip: one review at a time, with arrows, dots and a Pause button. It changes by itself every 6 seconds until a visitor touches it or presses Pause, and it never moves for people who have "reduce motion" switched on. Customers add their own rating two ways: the **Rate us** button under the strip, and a one-tap **How was ordering with us?** star rating on the last screen after they send an order (name taken from the order, first name only). Nothing appears on the shop until you approve it: open *Reviews -> Waiting*, then tap **Approve**, **Reject** or **Delete**. You can change your mind later with **Hide** and **Show on shop**. Ratings with no comment (such as the one-tap order rating) count towards the average but are not shown as a card. The average only shows once there are 5 approved ratings. After delivery you can send a customer your shop link with `#rate` on the end (for example `https://your-site.vercel.app/#rate`) and it opens the review form directly. To add a review you received on WhatsApp or Instagram, tap **Add a review myself**, ask their permission, and type exactly what they wrote. The tab shows how many are waiting, for example *Reviews (2)*.
* **Products tab.** Add, edit, hide, delete products, set exact prices and choose the 4 front photos per category.

Customers can only *send* an order or request. They can never read, change or delete anything. Reference photos are stored in a private bucket that only the owner can open.

## One-time setup (about 15 minutes)

1. **Create the database.** Make a free project at https://supabase.com using the owner's own account (not anyone else's). Note the project's region and keep the database password somewhere safe.
2. **Run the setup SQL.** Open `supabase/schema.sql`. At the very bottom change `OWNER_EMAIL_HERE` to the owner's login email, **all lower case**. In Supabase open *SQL Editor -> New query*, paste the whole file, press *Run*. (If you forget to change the email, it stops with an error. That is on purpose.)
3. **Create the owner's login.** *Authentication -> Users -> Add user -> Create new user.* Type the same email and a strong password, and tick *Auto Confirm User*.
4. **Close sign-ups.** *Authentication -> Sign In / Providers* (or *Settings*): turn **off** "Allow new users to sign up". Now only the owner you created can log in.
5. **Connect the page.** *Project Settings -> API*. Copy the **Project URL** and the **anon / publishable key** into `config.js`. Never use the `service_role` key.
6. **Redeploy.** Commit the changed `config.js` to GitHub and Vercel redeploys by itself.

## Reviews: what the shop does before the database is connected
Until `config.js` is filled in, **Rate us** and the order-screen stars send the rating to the shop's WhatsApp number instead of saving it, and no average is shown. Three real customer messages (the beret photo and two thank-you notes the owner supplied) are built into the page and always show first in the strip, without stars, and they never count in the average. They are listed as `FEATURED_REVIEWS` near the top of the script in the shop page. Once the database is connected you can type the same three into the admin (*Reviews -> Add a review myself*) and ask to have them removed from that list so they do not appear twice. Once the database is connected, ratings are saved there and shown after you approve them. If you set the database up before reviews existed, open `supabase/schema.sql` again and run the whole file once more: it is safe to re-run and only adds the reviews part.

## Safety notes
* Customers can only *send* a review (through a locked function that always files it as waiting). They cannot read waiting reviews, approve their own, or change anything. A hidden field and a limit of 30 reviews an hour keep spam out; you approve everything anyway.
* The anon key in `config.js` is meant to be public. The rules in `schema.sql` are the real lock.
* Prices live in the database and show in the browser. Always check the amount against your records before confirming an order.
* Do not link to `/admin/` from the shop.

## Files
* `supabase/schema.sql`: tables (products, orders and requests, reviews), owner list, access rules, product photo storage and the private reference-photo storage.
* `admin/index.html`: the admin page (orders and products).
* `config.js`: the project URL and public key.
* `vendor/`: the Supabase browser library (kept here so the page works without any outside script).
* `vercel.json`: stops search engines and caches from keeping the admin page, and schedules the daily keep-awake check.
* `api/keepalive.js`: once a day the site quietly asks the database for one product. Supabase's free plan pauses a project after about a week with no activity; this daily check means a quiet week (no orders) never puts the shop to sleep. Nothing to configure: it reads the same `config.js`.
