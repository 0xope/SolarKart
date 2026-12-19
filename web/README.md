# Solar Kart – website (solarkart.vercel.app)

Hosts the Godot game and does all the wallet work. **No packages to install.**

```
web/
  index.html      page that shows the game full screen
  bridge.js       wallet connect (5 wallets), sign-in, balances -> talks to the game
  game/           put the Godot Web export here (index.html + its files)
  api/nonce.js    GET  /api/nonce    one-off value for the sign-in message
  api/login.js    POST /api/login    checks the wallet signature, returns a login token
  api/balance.js  GET  /api/balance  SOL + SGA balance of a wallet
  api/claim.js    POST /api/claim    pays the SGA a wallet WON (server-side record)
  api/results.js  POST /api/results  race server only: leaderboard points + SGA winnings
  api/shop.js     POST /api/shop     shop / upgrade payments, checked on-chain
  api/history.js  GET  /api/history  claims, purchases, pending winnings
  supabase/       SQL to run once in Supabase
  lib/            shared code (base58, tokens, signature check)
  test/           npm test (runs in Node, no internet needed)
```

## How connecting works

1. Player taps **CONNECT WALLET** in the game. The game shows the picker (Phantom, Solflare, Backpack, OKX, Trust).
2. The page checks which wallets it can see:
   - **Computer:** installed extensions show **DETECTED**. Others show **NOT INSTALLED** (opens the download page).
   - **Phone browser:** every wallet shows **OPEN APP**. Tapping opens Solar Kart *inside* that wallet app, which then asks to connect.
   - **Inside a wallet app:** that wallet shows **DETECTED**.
3. The wallet asks to **connect**, then to **sign a free message** (no transaction, no fee).
4. The server checks the signature and returns a login token (valid 7 days). Next visit: reconnects quietly, no new signature.
5. The game shows the SOL and SGA balance.

The login token is what the leaderboard and prizes will use to know who a player is.

## Set up (one time)

1. **Vercel account** → New Project → import the GitHub repo → **Root Directory: `web`** → Framework: **Other** → Deploy.
2. In Vercel → Project → **Settings → Environment Variables**, add (see `.env.example`):
   - `SESSION_SECRET`: make one with
     `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`
   - `SOLANA_RPC_URL`: `https://api.devnet.solana.com` for now (later a Helius mainnet URL)
   - `SGA_MINT_ADDRESS`: the SGA token mint (empty = SGA shows 0)
   - `ALLOWED_ORIGINS`: leave it EMPTY while testing. Later: your exact address, e.g. `https://solarkart-web.vercel.app` (add a custom domain with a comma)
3. **Supabase** (leaderboard, wallet history, SGA winnings, owned items): SQL Editor → run, once each, in this order:
   `supabase/leaderboard.sql`, `supabase/wallet_history.sql`, `supabase/sga_earnings.sql`, `supabase/inventory.sql`.
   Then set `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `RESULTS_SECRET` in Vercel, and the same
   `RESULTS_SECRET` + `RESULTS_URL=https://<site>/api/results` on the race server (Render).
   The race server also uses that key to read `/api/inventory` and check each racer's upgrades
   (optional `INVENTORY_URL` on Render if it lives somewhere else).
4. Export the game: Godot → Project → Export → **Web** → save as `web/game/index.html`. Commit + push. Vercel redeploys.

## Money rules (server side)
- **Owned items and upgrades live on the server** (`owned_items`, filled by `api/shop.js` after each
  paid buy). The game replaces its saved list with the server's list on wallet connect, so editing a
  save file gives nothing. Online, upgrades above what the wallet bought mark the match for review.

- **Winnings:** only the race server can report a match (`api/results.js`, secret key). It credits
  1st 50 / 2nd 30 / 3rd 20 / others 10 SGA + pickups (capped at 65 a lap) to wallets that finished
  and weren't flagged by the anti-cheat. A match id is paid once; at most `LB_DAILY_MATCHES` paid matches
  per wallet per day.
- **Claim:** `api/claim.js` pays only what the server credited (`sga_take` reserves it atomically;
  a failed transfer puts it back). Whatever the game sends is ignored.
- **Shop:** `api/shop.js` checks every payment on-chain before the item unlocks.

## Test before going live

- `cd web && npm test` (checks signatures, tokens, the bridge, phone links).
- **Computer:** Chrome with Phantom installed, set to **devnet**. Connect, sign, check the balance. Try "cancel" too.
- **Phone:** open the site in Safari / Chrome → pick each wallet → the app should open the site → connect.
- In each wallet's own browser, open the site directly → connect.

## Notes

- `vercel dev` can run it locally, but wallets need **https** to work on phones, so test phones on the deployed site.
- Telegram uses its own wallet SDK. It can reuse `/api/login` later so both give the same login token.
