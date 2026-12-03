# ScrapIt

The repo root is an Obsidian vault. `Home.md` is its index.

After adding, renaming, removing or re-describing a skill, or adding or removing a file in `src/`, run:

```bash
python3 tools/sync_vault.py
```

Add new skills as `skills/<name>/SKILL.md` with a `description:` in the front matter. Obsidian hides `.agents/`.

## Knowledge base

`Knowledge/` holds Scrap It notes: game overview, lessons from past games, and the realism art direction. Before modeling, texturing or lighting for Scrap It, read `Knowledge/Low Poly Art Direction.md` and follow its linked notes. Add new notes there and rerun the sync script.
