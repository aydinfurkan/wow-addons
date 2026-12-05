# WoW addons

My World of Warcraft addons for **WoW Forever**. Each folder is one addon: copy it into
`World of Warcraft\_forever_\Interface\AddOns\`.

| Addon | What it does | CurseForge |
| --- | --- | --- |
| [MageKit](MageKit/) | Quick Buff: one button that casts your next missing mage buff on you or your party | MageKit Forever (in review) |
| [HordeSense](HordeSense/) | Counts Horde players near you and plays a sound when a new one shows up | [HordeSense](https://www.curseforge.com/wow/addons/hordesense) |

## Releasing

Each addon has its own version (in its `.toc`) and its own CurseForge project.
To release one, zip just its folder, for example:

```
git archive --format=zip --prefix=MageKit/ -o MageKit-0.3.2.zip HEAD:MageKit
```

Tags are per addon: `magekit-v0.3.2`, `hordesense-v2.0.0`.
