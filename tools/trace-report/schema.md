# Offline performance reports

Run `node tools/trace-report/render.js build/profile.json build/profile.html`
on a development machine. Open the resulting file in a browser. All the data,
images and navigation are embedded. The report needs no server or network.

Only include the data you want the reader to see. A capture can include
addresses, trace text, images and detailed disassembly. Leave live captures
in the ignored `build/` directory.

## Input

Use a JSON object. All fields except page metadata are optional.

- `title`, `subtitle`, `device`, `captured`, `summary` are strings.
- `metrics` is an array of `{label,value,unit?,detail?}`. Use strings for formatted values.
- `timing` is `{title?,description?,label?,note?,unit?,total?,evidence?,rounding?,countLabel?,buckets:[{id,label,value,calls?,detail?,group?}],groups?}`. Buckets must be exclusive and numeric. The total is the measurement window in the stated units. Optional `group` is "runtime", "render", "bridge", "scheduler", or "other". Use `rounding` to explain when the total and bucket sum differ. Supply additional timing objects in `groups` to compare captures. Label each capture, specify its own total and use `note` to identify the test conditions. With multiple captures each bar spans its fraction of the full window.
- `frames` is `{title?,description?,label?,note?,evidence?,items:[{frame,ms,partial?,draws?,glTrips?,glMs?,drawMs?,readbackMs?,errors?,panelMs?,waitMs?,copyMs?,waitCopyMs?}],groups?}`. Flag partial rows to exclude them from interval summaries. `groups` can contain other frame objects for separate captures with a shared chart scale.
- `loopTitle` and `loopDescription` set the explorer heading and introduction. `loopGroups` is an optional array of `{id,label,description?,unit?}`. Groups are listed in the given order and ranked separately. Use the description to identify the source, denominator and sampling unit.
- `loops` is an array of `{id,label,group?,address?,module?,tier?,samples?,share?,observed?,summary?,evidence?,related?,defaultLayer?,layers?}`. Use the cohort ID for `group`. Samples are counts in the cohort's named unit. Share is a numeric percentage of that cohort's denominator (e.g. 12.7). Observed is a short display string. Use `related:[{id,label?}]` for exact or explanatory cross-cohort jumps. Layer keys are `pseudo`, `x86`, `uops`, `wasm`, `forth`, `aarch64` in that order. Use `defaultLayer` to override the initial choice of the first populated layer.
- The optional `pseudo` layer explains a trace in pseudocode. Use status `explained` and link each step to the captured instructions. The report includes this tab when a trace supplies pseudocode. Search covers its text and summary.
- Each layer is `{title?,status?,summary?,evidence?,rows:[{id?,address?,text,note?,links?}]}`, where status is "explained", "measured", "captured", "static", or "missing". Each link is `{layer,id,label?,loop?}`. Omitting `loop` targets the given row in the current loop. Providing `loop` targets that loop ID and crosses cohorts when needed. A layer may instead have a `text` field for multiline code.
- `counters` is an array of `{label,value,detail?}`. Separate windows or probes can be represented with `counterGroups:[{title,description?,evidence?,items}]`, using the same counter objects in `items`.
- `evidence` is an array of `{id,title,kind?,summary?,text?,image?,alt?,caption?,cover?,coverPosition?,coverCaption?,table?}`. The image field is a local path relative to the dataset (or a data URI). Optional text may hold raw logs. By default, the first image serves as the overview image. Set `cover:true` to choose another. Optional `coverPosition` crops the overview photo using CSS object-position while preserving the full image in the evidence panel. An optional table contains `{label?,columns:[string],rows:[[string|number]]}`.
- `notes` is an array of strings or `{title,text}` objects.

Use IDs that remain stable across runs. A fragment like
`#trace/load/wasm/w1` opens the corresponding loop, layer and row.
Rows without IDs use one-based line numbers. The renderer checks links and
duplicates before it writes a file.

For a minimal synthetic trace with a cross-layer and a cross-group link,
see [the regression test](../../test/trace-report.js). Run it with
`node test/trace-report.js`.
