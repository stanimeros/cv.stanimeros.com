# cv.stanimeros.com

My CV as a single static page (light theme): HTML and [Tailwind CSS](https://tailwindcss.com) v4, compiled at build time, with
no JavaScript. Hosted on Cloudflare Pages.

```sh
npm install
./deploy.sh           # build dist/ (dry run)
./deploy.sh --serve   # build and preview at http://localhost:4321
./deploy.sh --yes     # build and deploy to Cloudflare Pages
```

- `src/index.html`: the content. `src/style.css`: theme and component classes.
- The first `--yes` run creates the Pages project `cv`, attaches `cv.stanimeros.com` and adds the DNS record.
- The deploy needs `CLOUDFLARE_API_TOKEN` (Pages edit, DNS edit on the zone) in the environment, or in the file
  `CF_ENV_FILE` points to. It is never stored in this repo.

The LaTeX/PDF CV is kept elsewhere. When it changes, update `src/index.html` to match.
