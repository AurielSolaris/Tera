# Gallery

Each partner has their own gallery — `/partner/:id/gallery`. Pictures live in
a folder tree, carry tags, and can be searched.

A gallery from before 0.3.0 opens as a flat root folder of untagged images,
which is exactly how it looked then.

## Import

Multi-select through `image_picker`, then `PartnerImageService.processGallery`:
10 MB cap, long side capped at 1600px, re-encoded to PNG. Files with the wrong
extension are counted and reported as skipped rather than failing the batch.
New pictures land in whichever folder is open.

## Reaching the actions

Caption, Tags, Move to folder, and Delete are reachable three ways, and all
three are registered on **every** platform rather than behind a build check —
a mouse plugged into an Android tablet gets right-click, and a touchscreen
laptop keeps long-press:

| Gesture | Where |
|---|---|
| Right-click (secondary tap) | any tile, or the picture in the viewer |
| Long-press | any tile, or the picture in the viewer |
| ⋮ in the app bar | the fullscreen viewer |

Only the menu's *presentation* is conditional, in `showGalleryMenu()`: a
right-click gets a popup anchored to the pointer, and everything else gets a
bottom sheet on touch platforms and an anchored popup on desktop — a sheet
sliding up from the bottom of a large window in answer to a right-click would
feel wrong.

Long-press stays on each tile's own `InkWell` rather than on the wrapping
`_ContextMenuRegion`, so the ripple is preserved and two recognisers can't
fire on one press.

The viewer's menu acts on whichever picture is on screen, so you never have to
back out to the grid to file or tag something you are looking at. Deleting the
last picture closes the viewer; deleting any other advances to its neighbour.

## Folders

`gallery_folders` — one tree per partner, `parent_id` null at the root,
cascading with the partner.

- Nesting is capped at 5 deep, so the breadcrumb still fits on a phone.
- Long-press a folder to rename, move, or delete it.
- A folder cannot be moved inside itself; `isDescendantOf` blocks it.

**Deleting a folder never deletes what is inside it.** Its pictures and
subfolders move up to where it was, and the dialog says so with the count
before you confirm. `gallery_images.folder_id` deliberately has no foreign
key: a picture must be able to outlive the folder it sat in, and an id
pointing at a folder that no longer exists reads as the root.

## Tags

Free-form, lowercase, `#`-stripped, up to 24 characters and 15 per image. The
tag editor suggests tags already in use elsewhere in the gallery, so the
vocabulary stays consistent without a controlled list.

Tags show as an overlay on the thumbnail and as filter chips above the grid,
ordered by how often they are used.

## Search

The search field matches captions and tags; a `#term` restricts the term to
tags only. Multiple terms narrow rather than widen — every term must match,
the same rule the lore hub uses.

Searching and tag filtering look through the **whole gallery**, not just the
open folder — otherwise a tag you know exists would come back empty. The
result count says so plainly.

## Schema

```sql
gallery_folders(id, partner_id → partners, parent_id → gallery_folders,
                name, created_at)
gallery_images(id, partner_id → partners, bytes, caption,
               tags TEXT DEFAULT '[]', folder_id, created_at)
```

Both columns on `gallery_images` were added additively; existing rows read as
untagged and at the root. See [architecture/database.md](../architecture/database.md).

## Tests

`test/gallery_test.dart` (30) — the tree helpers, search and tag ranking,
SQLite round-trips, and that deleting a folder keeps its pictures. The widget
tests walk folders, tag chips, and cross-folder search, then drive the real
gestures: a long-press and a synthesised secondary-button press both open the
menu, an existing image is moved into a subfolder and tagged through it, and
deleting the last picture from the viewer's ⋮ closes the viewer.
