// Runs once a day (see "crons" in vercel.json). It asks the database for one product row,
// so Supabase always sees recent activity and never pauses the free project for being idle.
// It reads the same two public values as the shop (config.js), so there is nothing extra to set up.
module.exports = async (req, res) => {
  try {
    const host = req.headers['x-forwarded-host'] || req.headers.host;
    const js = await (await fetch('https://' + host + '/config.js')).text();
    const url = (js.match(/supabaseUrl:\s*'([^']+)'/) || [])[1];
    const key = (js.match(/supabaseAnonKey:\s*'([^']+)'/) || [])[1];
    if (!url || !key || url.includes('YOUR_')) return res.status(200).json({ ok: false, why: 'config.js not filled in yet' });
    const r = await fetch(url + '/rest/v1/products?select=id&limit=1', {
      headers: { apikey: key, Authorization: 'Bearer ' + key }
    });
    res.setHeader('Cache-Control', 'no-store');
    return res.status(200).json({ ok: r.ok, status: r.status, at: new Date().toISOString() });
  } catch (e) {
    return res.status(200).json({ ok: false, why: String(e && e.message || e) });
  }
};
