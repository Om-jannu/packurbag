# Contributing to Packurbag

Thanks for helping. Ask questions and share ideas in [Discussions](https://github.com/Om-jannu/packurbag/discussions). Report bugs and request features with the [issue forms](https://github.com/Om-jannu/packurbag/issues/new/choose). Security problems go through [SECURITY.md](SECURITY.md), not public issues.

The owner reviews and merges every pull request. For anything bigger than a small fix, open a discussion or issue first so you do not spend time on something that will not be merged.

## Running each part

The README has full setup notes. In short:

- **Mobile** (`mobile/`): Flutter **3.44.8** (pinned in the workflows). `flutter pub get`, then `flutter analyze` and `flutter test`. Run on a device or emulator with `flutter run`.
- **Server** (`server/`): Node 22. `npm ci`, `npm run typecheck`, `npm test`. Tests start a throwaway MongoDB, so no database setup is needed.
- **Web** (`web/`): Node 22. `npm ci`, `npm run lint`, `npm run build`, `npm run dev` for a local site.
- **Release notes script**: `node --test .github/scripts/*.test.mjs`.

CI runs all of these on every pull request. They must pass before merging.

## Conventions

- Never commit secrets or `.env` files. Use environment variables, and keep `.env.example` files current.
- Everything stays free: no paid services or APIs.
- Server changes are additive. Older app versions stay in use, so do not remove or rename fields or routes they call. If the server change and an app change ship together, deploy the server first.
- Follow the style of the surrounding code. Keep changes small and focused.
- User-facing changes update the changelog (`web/src/app/changelog/page.tsx`). Changes to what data is collected or sent update the privacy page and the README.
- Do not post real documents, passwords, recovery codes or emergency contacts in issues or pull requests.

By taking part you agree to the [Code of Conduct](CODE_OF_CONDUCT.md).
