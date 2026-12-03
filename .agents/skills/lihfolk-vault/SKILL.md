---
name: lihfolk-vault
description: Search and apply Roblox game development knowledge, bug fixes, checklists, and assets from the local LihFolk Vault V2 and LihFolk Asset Pack. Use when working on Roblox Luau, Studio, remotes, DataStores, UI, worldbuilding, modelling, VFX, animation, design, monetisation, performance, security, or publishing.
---

# LihFolk Vault V2 & Asset Pack

Local paths:
- **Vault root:** `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2\LihFolk Vault V2`
- **Plugin/skills root:** `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2`
- **Asset Pack (`LIHFOLK_ASSETS`):** `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Asset Pack`

## Workflow

1. **One call first:** Run:
   ```powershell
   python "C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2\LihFolk Vault V2\_tools\vault.py" "<the task or bug in plain words>"
   ```
   (Use `py` if `python` is not on PATH.)
   It prints the best 3 notes' TL;DR bullets and section lists, plus matching lines from `SYMPTOMS.md` (`symptom | cause | fix | note`) for bugs. Use `--paths` for titles only or `-k 5` to widen.

2. **No Python, or a miss?**
   - Grep `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2\LihFolk Vault V2\INDEX_SLIM.md` (`title | path | tags`) for exact API names.
   - Grep `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2\LihFolk Vault V2\SYMPTOMS.md` for what the bug looks like.
   - Read `ROUTER.md` only at the start of a long multi-topic session.

3. **TL;DR before sections:**
   For notes found another way (1–2 best notes, up to 4 for big tasks), read only the `tldr:start` block first (`grep -A 10 "tldr:start"`).

4. **Open a full section only when needed:**
   ```powershell
   python "C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Vault V2\LihFolk Vault V2\_tools\vault.py" --read "<title>" "<heading words>"
   ```
   Never read whole large notes.

5. **Accuracy over savings (non-negotiable):**
   For high-stakes work (player data/DataStores, purchases/receipts, paid random items/policy, remotes/security, anything shipping to live players), always read the note's full `## Common mistakes` and `## Checklist` sections, plus the section holding the exact numbers or API rules you are about to use. Never cite a number only seen in a TL;DR without opening its section.

6. **Trust labels & citations:**
   - Prefer `Roblox docs` and `Measured`; verify `Unverified` claims; never invent APIs or asset IDs.
   - Cite the note titles you used.

7. **Assets (`LIHFOLK_ASSETS`):**
   - Start with `C:\Users\tdev\Downloads\LIH.FOLK.VAULT.V2.FULL\LihFolk Asset Pack\INDEX.md`.
   - Use only rows listed in the catalogues.
