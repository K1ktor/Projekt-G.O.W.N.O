# Chicken Filter

## How it works

- **FIRE / click:** a photo. Whoever is closest to the aim line (small aim assist, line of sight needed) becomes a chicken for 5 s (thief 2.5 s): runs normally, no weapons, a jump lays an egg. A photo of nobody costs half the cooldown.
- **ALT, traffic cone:** you look like a traffic cone for 10 s (cooldown 20 s). A hit, using the weapon or picking up loot ends it.
- Effects `Chicken` and `Cone` in `WeaponStatus`: every client hides the body and draws the model instead. The character is not scaled or replaced.

## Numbers

`src/shared/Weapons/ChickenFilter.luau`, `src/shared/WeaponStatus.luau`; range 60, cooldown 9 s, damage 10 in `Config.WeaponList`.

## Review log

1. Correctness: after the effect in first person the own body would have stayed visible inside the camera. **Fixed:** it is shown again only when the camera is outside the head.
2. Abuse: a thief could walk home with loot as a traffic cone. **Fixed:** loot ends the disguise.
3. Feel: the frame and flash were drawn for photos on other islands. **Fixed:** 450 stud limit.

## Check in Studio

- Hiding real avatars (layered clothes, accessories, the tool in the hand, R6), and that everything is visible again afterwards.
- Name tag, title aura and the 3 influencers behind the player give the cone away. Funny or annoying?


Test: `lune run tests/weapon_pack2_test server` and `... client chicken_filter` (one file for the five weapons of 2026-12-25).
