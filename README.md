# Solitaire

Klondike solitaire for the GNUstep desktop. The cards, backs and table are
vector drawings made in code, so they stay sharp at any card size and at a
display scale of 2, and the table follows the Light and Dark appearance.

- Draw one or three, standard scoring or none, unlimited passes through the stock
- Drag a card or a run; the drop target lights up and a bad drop slides back
- Double-click (or right-click) a card to send it to a foundation; safe cards
  go up by themselves and a won game finishes itself
- Unlimited undo and redo, Hint, Restart
- Numbered deals: Game › Choose Deal… replays any deal number
- Statistics for draw one and draw three, kept in the user defaults
- The game in progress is saved on quit and offered back on the next launch
- Four-colour deck option and three card backs
- Keyboard play: arrow keys move between piles and cards, Space picks up and
  drops, Return sends a card to a foundation, D draws, H shows a hint

## Building

Solitaire uses gnustep-make, the GNUstep Objective-C 2 runtime and ARC.

```sh
. /System/Library/Makefiles/GNUstep.sh    # or your GNUstep.sh
gmake
openapp ./Solitaire.app
```

## Keyboard

| Keys | Does |
| --- | --- |
| ⌘N | New game |
| ⌘R | Restart this deal |
| ⌘J | Choose deal… |
| ⌘Z / ⇧⌘Z | Undo / Redo |
| ⌥⌘S | Statistics |
| ← → ↑ ↓ | Move between piles and cards |
| Space | Pick up / drop |
| Return | Send to a foundation |
| D | Draw from the stock |
| H | Hint |

## Licence

BSD-2-Clause. Copyright (c) 2026 Joseph Maloney. See [LICENSE](LICENSE).
