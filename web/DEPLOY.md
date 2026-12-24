# Put the web version online

The web version runs on Cloudflare Workers. One Worker serves the page, and one Durable Object runs each room. The game needs no database.

## First time

1. Make a free account at <https://dash.cloudflare.com/sign-up>.
2. Sign in on this computer. A browser window opens, and you approve the access:

   ```bash
   npx --prefix web wrangler login
   ```

3. Choose the final name before the first deployment. The field `name` in `wrangler.jsonc` becomes a part of the address: `https://<name>.<your account>.workers.dev`.
4. Deploy:

   ```bash
   npm --prefix web run deploy
   ```

5. Test the real server:

   ```bash
   npm --prefix web run check:server -- https://<name>.<your account>.workers.dev
   ```

## Your own domain

The DNS of the domain must be at Cloudflare. Add this line to `wrangler.jsonc`, and deploy again:

```jsonc
"routes": [{ "pattern": "play.example.com", "custom_domain": true }]
```

## Automatic deployment

The workflow `.github/workflows/web.yml` deploys each web change on `main`. It does nothing until you add these values to the GitHub repo:

| Name | Type | Content |
| --- | --- | --- |
| `CLOUDFLARE_ACCOUNT_ID` | Variable | The account ID from the Cloudflare dashboard |
| `CLOUDFLARE_API_TOKEN` | Secret | An API token from the template **Edit Cloudflare Workers** |

A deployment closes all open rooms. The players then see a message, and they can create a new room.

## Limits of the free plan

These values are from the Cloudflare documentation of December 2026.

| Limit | Value each day | Meaning for the game |
| --- | --- | --- |
| Duration | 13,000 GB-s | About 28 hours of open rooms, for all rooms together |
| Requests | 100,000 | 20 messages from players count as 1 request |

A room that nobody uses closes after 1 minute without people, or after 30 minutes without activity. If the game reaches a limit, new rooms fail until the next day (00:00 UTC). "Play on this device" always works.
