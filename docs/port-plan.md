# Initial port plan

The plan targeted New 3DS family systems. The upstream audit used revision `6b93a64d694d59472375467648868ae4521d6706`.

| Area | Porting work |
| --- | --- |
| LÖVE 11.3 and Box2D | Adapt Fixture calls to LÖVE Potion's Shape API and verify contacts, sensors, and physics timing. |
| Steam | Provide platform replacements for initialization, achievements, and presence. |
| Rendering | Fit the 480×270 world on the top screen and convert textures. Defer desktop shader and stencil effects. |
| Input and saves | Use the Circle Pad or D-pad in combat and buttons or touch in the shop. Test SD save paths and loading. |
| Audio | Test original formats, streaming, memory, and voice limits. |

The libctru demo tested screens, buttons, and touch. The Lua prototype verified steering and contacts on desktop Box2D and completed 600 updates with both screens in Azahar. These demos are in `experiments/`.

The first upstream build booted the original menu, bought a hero through the shop, and ran an eight-enemy fight in Azahar. It used converted textures and a compatibility patch for `Group:update` on Lua 5.1. [Early measurements](performance/perf-02/README.md) · [Current architecture](platform-architecture.md)
