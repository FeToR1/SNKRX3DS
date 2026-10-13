# Dual-screen UI design

The top screen is 400×240 and the touch screen is 320×240. The six mockups cover the shop, artifacts, battle, hero inspection, passive selection, and arena clear. The Lua UI and the pen.dev generator share geometry from `port/design.lua`.

Open the local `untitled.pen` in pen.dev. It uses upstream references, icons, and rasterized text in the original fonts. The document, layers in `design/pen-assets/`, and exports in `docs/design/pen/` are local working files.

```powershell
python scripts/prepare-pen-design.py shop
python scripts/pen-client.py execute --args .tools/pen-shop.json
```

Other stages are `components`, `items`, `battle`, `inspect`, and `passives`. For a preview export, prepare the `export` stage, run the generated `.tools/pen-export.json`, then run `python scripts/export-pen-previews.py`.

[Azahar screenshots](../screenshots/) · [Integration results](../test-results/)
