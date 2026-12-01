# Phase 3 — WordPress → Hugo Cutover Runbook

**Goal (transitional variant):** `marcelioleal.com` serves the Hugo site from Netlify, WordPress stays alive at `old.marcelioleal.com` as a safety net, inbound WP URLs 301 to Hugo equivalents, Search Console reports no new 404s after the cutover window. Decommission WP whenever ready — no hard deadline.

**Window:** ~7 days end-to-end (D-3 preflight → D cut → D+7 monitor).
Cut itself is a ~30-min window on a weeknight (never Friday evening).

## Infrastructure snapshot (verified 2026-11-30)

| Thing | State |
|---|---|
| WordPress host | WordPress.com (confirmed via `host-header: WordPress.com`) |
| Apex A records | `192.0.78.225`, `192.0.78.176` (WP.com's edge IPs) |
| Authoritative DNS | `ns1.wordpress.com`, `ns2.wordpress.com`, `ns3.wordpress.com` → **edit records via WP.com's DNS Zone Editor**, no registrar to log into |
| Email | Google Workspace MX records (stay untouched during the cut) |
| Hugo staging | `https://new.marcelioleal.com/` on Netlify, builds from `main` |
| `old.marcelioleal.com` | does not exist yet — created on D-day |

**What's NOT needed in this variant:**
- No domain transfer to Cloudflare / Registro.br / anywhere else.
- No nameserver change.
- No WordPress backup/export (WP keeps serving at `old.marcelioleal.com`).
- No immediate decommission deadline.

**What DOES need confirmation before D-day:**
- Your WordPress.com **plan level** (determines whether you can add `old.marcelioleal.com` as a connected domain to the WP site). Personal/Premium/Business all support connecting a subdomain; Free plan doesn't. See step D.3 below.

**Prerequisites verified in the pre-flight audit session:**
- `static/_redirects` covers 107/107 migrated posts on the WP-dated `/YYYY/MM/DD/slug/` path (99.1% live-tested against staging).
- Category / tag / static-page redirects verified.
- 2 known residual gaps, both low-severity, documented in [Known gaps](#known-gaps-accepted-pre-cut).

---

## Known gaps (accepted pre-cut)

1. **`/2008/05/02/1%c2%ba-de-maio/` → 404.** Netlify's redirect matcher silently ignores rule sources containing UTF-8 (the `º` ordinal). Rule is correctly byte-encoded in `_redirects` but doesn't fire. Low severity: 2008 post, no known external backlinks. Mitigation: monitor Search Console; if it shows up, add a manual rule using a wildcard pattern or rename the slug.
2. **`/?p=N` short-links don't 301.** Netlify's `Query=p=N` matcher doesn't fire (tried both `/*` and `/` source paths, plus `Query=` before/after the status code). WordPress's canonical URL has always been `/YYYY/MM/DD/slug/`, so `?p=N` was only used in the admin and rarely indexed. Mitigation: same — monitor Search Console.
3. **Missing migrated image: `/wp-content/uploads/2013/12/victoreleo.jpg`.** The `/wp-content/uploads/*` → R2 redirect fires correctly, but this specific file was never uploaded to R2 during Phase 2 — the migration script skipped it. Referenced by the post `startup-e-cto-as-solucoes-para-um-bom-casamento`. Mitigation: either find the original and `./scripts/upload-image.sh`, or edit the post to remove the broken `<img>` reference.

None of these block the cut. (1) and (2) are fixable in-flight if Search Console surfaces them; (3) is cosmetic.

---

## Variables to fill in before you start

| Placeholder | Value |
|---|---|
| `<NETLIFY_SITE_NAME>` | `newsite-marcelioleal` (staging site on Netlify) — confirm in Netlify dashboard → Site settings → Site details |
| `<NETLIFY_APEX_IP>` | Netlify's load-balanced apex IP, currently `75.2.60.5` (confirm in Netlify dashboard → Domain settings → DNS when you add the apex) |
| `<WP_ADMIN_URL>` | `https://marcelioleal.com/wp-admin/` (today) → will become `https://old.marcelioleal.com/wp-admin/` after the cut |
| `<WP_COM_DNS_EDITOR>` | `https://wordpress.com/domains/manage/marcelioleal.com/dns/marcelioleal.com` (direct deeplink to WP.com's DNS Zone Editor) |

---

## D-3 — Pre-flight (three days before)

Goal: everything is ready so D-day is purely a DNS edit + two toml commits.

### D-3.1 Freshen the redirects audit
```bash
cd ~/workspace/newsite
/opt/homebrew/bin/python3 scripts/generate_redirects.py
git diff static/_redirects
# Expect: zero diff. If there's a diff, commit it.
```

### D-3.2 Lower DNS TTL on the apex
In WordPress.com's DNS Zone Editor (`<WP_COM_DNS_EDITOR>`):
- [ ] For the `A` records on `marcelioleal.com`: change `TTL` to `300` (5 min). WP.com's panel may default to `3600` or hide the TTL field — if hidden, it's already at WP.com's default (usually 300). Note the current values.

Why this matters: TTL = how long resolvers cache the current record. Lowering 3 days before means when you flip the record on D-day, the whole internet converges in ~5 min instead of hours.

### D-3.3 Note down the current DNS state (for rollback)
Create `backups/dns-pre-cutover.txt`:
```
marcelioleal.com (apex)
  A    192.0.78.225   TTL=300
  A    192.0.78.176   TTL=300

MX (Google Workspace — DO NOT TOUCH)
  10  aspmx.l.google.com
  10  aspmx3.googlemail.com
  10  aspmx2.googlemail.com
  10  alt1.aspmx.l.google.com
  10  alt2.aspmx.l.google.com

TXT (any SPF / DKIM / verification records — DO NOT TOUCH)

Nameservers (DO NOT TOUCH)
  ns1.wordpress.com
  ns2.wordpress.com
  ns3.wordpress.com
```
Screenshot the WP.com DNS Zone Editor as a visual backup.

### D-3.4 Add both domains to Netlify
- [ ] Netlify dashboard → `<NETLIFY_SITE_NAME>` → Domain settings → **Add custom domain** → `marcelioleal.com`.
- [ ] Same screen → Add `www.marcelioleal.com`.
- [ ] Netlify will say "Awaiting external DNS" for both — expected. It auto-provisions a Let's Encrypt cert once DNS points in on D-day.

### D-3.5 Confirm `old.marcelioleal.com` can be added to the WordPress site
This is the one WP.com-plan-dependent step:
- [ ] WP.com admin → **Upgrades** → **Domains** → look for "Add a domain" or "Connect a subdomain".
- [ ] Try adding `old.marcelioleal.com` as a **connected subdomain**. WP.com may:
  - **(Business/Commerce plan)**: accept and prompt you to add a DNS record → noted, done on D-day.
  - **(Personal/Premium plan)**: may still accept it — subdomains are generally allowed with any paid plan; worst case it asks for a $5-10/yr fee.
  - **(Free plan)**: refuse. Fallback: use `marcelioleal.wordpress.com` as the "old" URL — bookmark it, no DNS needed. Skip D.3 below.
- [ ] Don't click "Finish" yet — you're just verifying the plan supports it.

### D-3.6 Pre-flight crawl
```bash
cd ~/workspace/newsite
./scripts/preflight_crawl.sh
```
Expect: **121 pass, 1 fail** (known `1º-de-maio` UTF-8 gap). Any other failure → debug before D-day.

### D-3.7 Smoke-test the Hugo site end to end
Open `https://new.marcelioleal.com/` and manually hit:
- [ ] Home loads, newsletter CTA works
- [ ] Any 5 posts from the home feed load
- [ ] `/recomendacoes/` + 2 subpages
- [ ] `/en/` loads
- [ ] RSS feed `https://new.marcelioleal.com/index.xml` is valid XML
- [ ] Sitemap `https://new.marcelioleal.com/sitemap.xml` lists every slug
- [ ] 404 page renders (e.g. `/does-not-exist-abc123/`)
- [ ] Search box (Pagefind) returns results for "paraense"

---

## D-1 — Dry-run (day before)

### D-1.1 Rebuild the Hugo site locally
```bash
cd ~/workspace/newsite
rm -rf public resources .hugo_build.lock
hugo --gc --minify
```
Expect: zero build errors, warnings OK.

### D-1.2 Confirm Netlify build pipeline green
- [ ] Netlify dashboard → Deploys → last build is green.
- [ ] If red: fix before D-day.

### D-1.3 Re-run pre-flight crawl
```bash
cd ~/workspace/newsite
./scripts/preflight_crawl.sh
```
Expect: 121 pass, 1 fail (`1º-de-maio` known gap). Any new failure → debug before D-day.

### D-1.4 Verify TTL at 300
```bash
dig marcelioleal.com @8.8.8.8 | /usr/bin/grep -A1 "ANSWER SECTION"
```
Expect: current A records (192.0.78.x) with TTL ≤ 300.

### D-1.5 Prep a terminal with WP.com DNS + Netlify tabs open
D-day is faster if you're not clicking around.

---

## D-day — The cut (~30 min window)

**Pick a low-traffic weeknight (e.g. Tuesday 21h-22h BRT).** Never Friday.

The sequence matters: **(1) prep Hugo to accept apex → (2) connect `old.marcelioleal.com` to WP → (3) flip apex A records → (4) verify.** Doing (3) before (2) leaves WP temporarily unreachable; doing (2) before (1) is harmless but wastes a few minutes.

### D.1 Sanity re-check (T-5 min)
```bash
PATH=/usr/bin:/bin
/usr/bin/curl -sI https://new.marcelioleal.com/ | /usr/bin/head -1
# Expect: HTTP/2 200 (Hugo staging healthy)
/usr/bin/curl -sI https://marcelioleal.com/ | /usr/bin/head -3
# Expect: HTTP/2 200 + host-header: WordPress.com (WP apex healthy)
```

### D.2 Flip `hugo.toml` baseURL + `HUGO_ENV`
```bash
cd ~/workspace/newsite
```
Edit `hugo.toml`:
```toml
baseURL = "https://marcelioleal.com/"
```
Edit `netlify.toml` → bump `HUGO_ENV` under `[context.production.environment]`:
```toml
[context.production.environment]
HUGO_ENV = "production"
```
The staging `HUGO_ENV = "staging"` made PaperMod emit `<meta robots="noindex,nofollow">`. Flipping to `production` removes that so Google can index.

Commit + push:
```bash
git add hugo.toml netlify.toml
git commit -m "cutover: flip baseURL to apex marcelioleal.com + HUGO_ENV=production"
git push origin main
```
Netlify starts building. Keep the deploy tab open; wait for it to go green (~90s).

### D.3 Connect `old.marcelioleal.com` to WordPress
This is the piece that keeps WP reachable after the apex flips to Netlify.

**Path A — WP.com plan supports subdomain connection (most paid plans):**
- [ ] WP.com admin → **Upgrades → Domains → Add a domain → Use a domain I own** → type `old.marcelioleal.com`.
- [ ] WP.com will auto-add the DNS records for you (since you're on WP's nameservers).
- [ ] After it's attached, open the site's **Settings → General** → change *Site Address (URL)* to `https://old.marcelioleal.com` so WP generates canonical URLs with the new hostname.
- [ ] Also under **Settings → Reading** → check **"Discourage search engines from indexing this site"** (prevents duplicate-content penalty between Hugo at apex and WP at old.).

**Path B — WP.com plan does NOT support it (Free plan, or Personal without the subdomain feature):**
- [ ] Skip this step.
- [ ] Access WP from now on via `https://marcelioleal.wordpress.com` (WP's free subdomain, always available).
- [ ] Still check **Settings → Reading → Discourage search engines** so Google doesn't index the `wordpress.com` URL.

**Expected after this step:** WP is reachable at `https://old.marcelioleal.com/` (Path A) or `https://marcelioleal.wordpress.com/` (Path B). The apex `marcelioleal.com` still serves WP — DNS hasn't flipped yet.

### D.4 Flip the apex DNS to Netlify
Open `<WP_COM_DNS_EDITOR>`:

**Apex `marcelioleal.com`:**
- [ ] Delete both current `A` records (`192.0.78.225`, `192.0.78.176`).
- [ ] Add one new `A` record:
  ```
  Name: @    Type: A    Value: 75.2.60.5    TTL: 300
  ```
- [ ] (WP.com's DNS editor doesn't support ANAME/ALIAS for the apex; the single A record pointing to Netlify's load balancer is fine.)

**`www.marcelioleal.com`:**
- [ ] If there's currently a CNAME → `marcelioleal.com`: change to:
  ```
  Name: www    Type: CNAME    Value: <NETLIFY_SITE_NAME>.netlify.app    TTL: 300
  ```
- [ ] If there's currently an A record: delete it, add the CNAME above.

**Leave untouched:**
- MX records (Google Workspace — email keeps working).
- TXT records (SPF, DKIM, any domain verification).
- The NS records (they stay on wordpress.com).

### D.5 Wait for propagation (~5 min thanks to lowered TTL)
```bash
PATH=/usr/bin:/bin
for i in 1 2 3 4 5 6 7 8 9 10; do
  /bin/sleep 30
  ip=$(/usr/bin/dig +short marcelioleal.com @8.8.8.8 | /usr/bin/head -1)
  echo "try $i: marcelioleal.com → $ip"
  if [ "$ip" = "75.2.60.5" ]; then echo "✓ DNS switched"; break; fi
done
```

### D.6 Confirm TLS cert provisions on apex
```bash
PATH=/usr/bin:/bin
/usr/bin/curl -sI https://marcelioleal.com/ | /usr/bin/head -3
# Expect: HTTP/2 200 + server: Netlify
```
If you see `SSL handshake failed`: Netlify is still provisioning the cert. Wait 2 min, retry. If still broken after 5 min, check Netlify dashboard → Domain settings → **Verify DNS configuration**.

### D.7 Verify the critical URL classes via the preflight script
```bash
cd ~/workspace/newsite
BASE_URL=https://marcelioleal.com ./scripts/preflight_crawl.sh
```
Expect: **121 pass, 1 fail** (same known `1º-de-maio` UTF-8 gap — the production parity check). Any new failure → investigate, rollback if needed.

Also confirm WP is still reachable at the new URL:
```bash
/usr/bin/curl -sI https://old.marcelioleal.com/ | /usr/bin/head -3
# Expect: HTTP/2 200 + host-header: WordPress.com
```

### D.8 Set apex as primary in Netlify + canonical redirect
- [ ] Netlify dashboard → Domain settings → **Set `marcelioleal.com` as primary domain**.
- [ ] This auto-creates the 301 redirect `www.marcelioleal.com` → `marcelioleal.com` (canonical).

### D.9 Re-submit sitemap to Google Search Console
- [ ] Add a new property `https://marcelioleal.com` in Search Console (if not already).
- [ ] Sitemaps → Submit `https://marcelioleal.com/sitemap.xml`.
- [ ] Also submit `https://marcelioleal.com/en/sitemap.xml` if present.
- [ ] (The old `marcelioleal.com` WP property keeps its historical data — no need to delete.)

**CUT DONE. Start the watch.**

---

## D+0 (same night) — smoke test

- [ ] Open `https://marcelioleal.com/` in an incognito window. Does it look right?
- [ ] Open `https://old.marcelioleal.com/wp-admin/` — WP admin logs in cleanly (Path A) or `https://marcelioleal.wordpress.com/wp-admin/` (Path B).
- [ ] Test a shared link from social: paste `https://marcelioleal.com/` somewhere (don't post).
- [ ] Visit at least 3 posts from different years on apex.
- [ ] Test the newsletter signup form.
- [ ] Check theme toggle works.
- [ ] Open your Google Workspace mail — confirm email still sends/receives (if a message drops, MX got clobbered).

If anything major broken: see [Rollback](#rollback-procedure-any-day) below.

---

## D+1 to D+7 — First week monitoring

### Daily checks (5 min)
- [ ] Google Search Console → **Coverage** report → "Pages with errors" count. Should trend flat or down.
- [ ] Google Search Console → **Performance** → compare daily impressions vs prior week. A 10-30% dip is normal during index swap; >50% is a red flag.
- [ ] Netlify → **Analytics** (or Umami/Plausible if set up) → compare daily unique visitors vs prior 7-day avg. Same tolerance.
- [ ] Netlify → **Functions/Logs** → scan for spike in 4xx/5xx.
- [ ] `curl -sI https://marcelioleal.com/ | head -3` → confirm still serving Hugo (`server: Netlify`).
- [ ] `curl -sI https://old.marcelioleal.com/ | head -3` → confirm WP still reachable (sanity).

### When Search Console flags 404s
1. Note the exact URL pattern.
2. If it's one of the [known gaps](#known-gaps-accepted-pre-cut), ignore it. If a new pattern, address:
   - Add manual entry to `static/_redirects` (above the generated section) matching the pattern.
   - Commit, push. Netlify auto-deploys in ~1 min.

### When traffic drops >50%
Immediate rollback consideration — see [Rollback](#rollback-procedure-any-day). Most likely cause: DNS record not propagated to a large resolver. Check with `dig @1.1.1.1`, `dig @8.8.8.8`, `dig @9.9.9.9`.

---

## Decommission WordPress — whenever ready

Because WP survives at `old.marcelioleal.com` indefinitely, there's no hard deadline. Common triggers to finally shut it down:
- The WP.com subscription renewal is 30 days away and you'd rather not pay another year.
- Search Console has been clean for 30+ days.
- You've gotten tired of seeing `old.marcelioleal.com` in your bookmarks.

### Decommission.1 Final WordPress backup
- [ ] WP admin → Tools → Export → **All content** → download the `.xml`.
- [ ] Verify the backup opens (unzip, inspect head of the XML).
- [ ] Store in 2 places (local + cloud).

### Decommission.2 Downgrade / cancel the WP.com subscription
- [ ] WP.com admin → **Upgrades → Manage purchases** → either downgrade the site to Free (keeps the account) or delete the site (frees the account).
- [ ] If you delete, `old.marcelioleal.com` stops resolving — remove its record from the DNS Zone Editor too (cleanliness).

### Decommission.3 Cancel domain-attached subscriptions
- [ ] Jetpack premium, Yoast, any premium plugin subscriptions.
- [ ] Any email forwarding on WP (if any — Google Workspace is independent of WP).
- [ ] Analytics accounts (GA/Clicky/etc. stay — property still relevant).

### Decommission.4 Clean up DNS
- [ ] Remove the `old.marcelioleal.com` A records from the WP.com DNS Zone Editor.
- [ ] Keep the apex `marcelioleal.com` A record pointing to Netlify.
- [ ] MX / TXT records stay as-is.

### Decommission.5 Mark the roadmap complete
Update `.aimi/tasks/wordpress-to-hugo-migration/roadmap.json`:
```json
{"id": 3, "status": "completed"}
```
Then consider Phase 3.5 (custom images CDN at `images.marcelioleal.com`).

---

## Rollback procedure (any day)

If the cut goes wrong (Hugo returns 500s, cert refuses to provision, DNS doesn't propagate correctly, major content missing):

### Scenario A: same night (within a few hours)
1. Open `<WP_COM_DNS_EDITOR>`.
2. Restore the apex `A` records from `backups/dns-pre-cutover.txt`:
   ```
   marcelioleal.com   A   192.0.78.225   TTL=300
   marcelioleal.com   A   192.0.78.176   TTL=300
   ```
3. If you changed the `www` CNAME back to `marcelioleal.com`, revert that too.
4. DNS propagates in ~5 min (thanks to lowered TTL).
5. WordPress is back as the apex — nothing on WP was touched during the cut.
6. Netlify keeps serving `new.marcelioleal.com` as always (staging subdomain unaffected).
7. Investigate the failure, fix, retry on another night.

### Scenario B: D+1 to D+7
Same as A, but Google may have started indexing the new URLs. After restoring:
- Submit a "URL removal request" in Search Console for any inappropriately-indexed URLs.
- Expect 2-3 days for Google to re-crawl the restored WP state.

### Scenario C: post-decommission
WP has been deleted from WP.com. No rollback possible — fix forward on Hugo. (Your `.xml` backup is the only historical artifact.)

---

## Backup procedure (monthly, ongoing)

Per the project memory: a monthly backup procedure ships WITH Phase 3.

### Hugo backup (automated)
GitHub is the single source of truth — `git clone git@github.com:marcelioleal/newsite.git` gets you everything **except** media that lives in R2.

For the R2 media, add this cron entry (macOS LaunchAgent or crontab):
```cron
# First Sunday of each month, 03:00, snapshot R2 to a dated prefix
0 3 1-7 * 0 /usr/local/bin/rclone sync r2:marcelioleal-images r2:marcelioleal-images-backup/$(date +\%Y-\%m) --fast-list
```
(adjust `rclone` path per `which rclone`)

### WordPress backup (one-shot before Decommission)
Covered under *Decommission.1* above. Because WP survives at `old.marcelioleal.com` indefinitely in this transitional variant, no WP backup is strictly required at D-3 or D-day — only when you actually decide to turn WP off.

---

## Appendix — files touched during cutover

| File | Change | Diff size |
|---|---|---|
| `hugo.toml` | `baseURL = "https://marcelioleal.com/"` | 1 line |
| `netlify.toml` | `HUGO_ENV = "production"` under `[context.production.environment]` | 1 line |
| (optional) `README.md` | update deploy URL references from `new.marcelioleal.com` to `marcelioleal.com` | a few lines |
| (optional) `content/pt-br/posts/**/*.md` | any absolute-URL self-references | zero if the migration used relative |

Total code diff for the cutover itself: **~2 lines**. The real work is DNS + monitoring.
