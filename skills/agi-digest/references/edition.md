# Edition JSON

Input for `scripts/builddigest.go`. One file per edition.

```
go run /path/to/skills/agi-digest/scripts/*.go \
  -data edition.json \
  -css  /path/to/skills/agi-digest/references/digest.css \
  -out  digest
```

Output: `digest/index.html`, `digest/items/<slug>.html`, `digest/digest.css`.
Open `digest/index.html`.

## Top level

| Field | Meaning |
|---|---|
| `range` | Date range shown in the masthead, e.g. `"24 – 27 November 2026"` |
| `compiled` | Date the edition was built, shown in the top bar |
| `notCovered` | One line naming sources that could not be checked. Omit or leave empty to drop the footer |
| `lead` | Slug of the lead story (highest score) |
| `tops` | Slugs of the remaining top stories, up to 4, highest score first |
| `themes` | `[{ "name": ..., "items": [slug, ...] }]`. One entry per theme in SKILL.md step 4, in that order, each with at least one item not in `lead`/`tops` (backfill per the Themes rule in SKILL.md). The builder balances them across two columns |
| `papers` | Slugs of papers, 3 max. Omit to drop the section |
| `items` | Every item, in any order. Slugs must be unique and every slug referenced above must exist |

## Item

| Field | Meaning |
|---|---|
| `slug` | Filename for the item page. Lowercase, hyphenated |
| `title`, `org`, `date` | Headline, source name, publication date as shown on the source |
| `by` | Author(s), if the source names them. Optional |
| `url` | The original article. Linked from the index and the item page |
| `img` | An image URL copied verbatim from a fetched page: the article's `og:image` if visible, otherwise the first chart, figure or photo in its body (see SKILL.md step 6). Never invent one; leave empty for a text-only item |
| `imgAlt`, `caption` | Alt text; caption only when the image comes from a different page than `url`, e.g. `"Image: Understanding AI"` |
| `theme` | Short label in the kicker. Optional |
| `dek` | One or two sentences on the index |
| `standfirst` | Italic line under the headline on the item page |
| `body` | Paragraphs of the summary, 2–4, 150–250 words total. Paraphrase; report claims as claims |
| `points` | 3–4 bullets under "In short" |
| `further` | `[{title, url, note}]` under "Further reading" |
| `commentary` | `[{title, url}]` shown under the dek on the index, for takes on the same story |

## Rules

- Reader-facing copy only. Keep window defaults, "outside source list" tags and fetch caveats out of the page; put them in the chat reply. The one exception is a short sourcing note at the end of `body` when the original could not be read and the summary rests on secondary coverage.
- Every `img` must come from the fetched source page. A failed image removes itself at runtime, so a wrong URL silently blanks.
- Escape `&` as `&amp;` only inside raw HTML; in JSON values write plain text and let the builder escape it.
