# Owner input 2026-12-06: the pet silhouette in the ice changes on approach

## Verbatim

> І коли здалеку я підбігав до криги, то силует пета в ній змінився. Це треба поправити

## Cause (coordinator)

`IceLodLogic` (Codex audit 3.2, low-end budget): a block farther than NEAR 90 studs shows its body plan's
generic silhouette (Shared/Silhouette, 6-9 parts); inside NEAR the species' own PetBuilder shape (up to 40
parts) is swapped in. The ice is translucent, so the swap reads as the pet changing.

## Fix options (queued for the next free agent slot)

1. Preferred if the phone budget allows: always the species' own shape (measure parts/memory per streamed
   zone on a low-end device profile; StreamingEnabled limits what is loaded).
2. Otherwise a per-species far silhouette with the same proportions and outline (built from the species
   recipe, few parts), so the swap is not visible, plus a short cross-fade.
Never a different-looking shape at any distance.
