# Design
Packurbag marketing site (`web/`). World: the packed hard-shell suitcase with hotel-luggage stickers.
## Color
Teal-dark #043a47 is the case (hero, safety band, footer). Paper #edf4f5 and white alternate as body sections. Amber #f9a624 is the primary action and the closing band. Coral #ef533a only as a sticker fill with large bold white text (3.6:1, large text only). Secondary text: ink-soft #3a535d on light, mist #bfdde3 on teal-dark.
## Type
Plus Jakarta Sans (brand-pinned). Display 800, tracking -0.03em, balanced, max ~4.5rem. Body 16-18px, measure under 60ch. No eyebrows or kickers.
## Components
Sticker: round, oval or rounded label, 3px border plus inner ring, tilted, soft offset shadow, "slap" entrance (transform only). Pills for buttons. Phone mocks in PhoneFrame, tilted 2deg on the page. Packing-list rows with outlined check boxes. One focus ring: 3px amber with a teal-dark halo.
## Motion
One moment: stickers slap onto the phone on load. Everything is disabled under prefers-reduced-motion, and the hero mock loop stops.
