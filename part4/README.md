# Part 4 – Run it for real: 10,000 rows, 50 orders in the background, debugging bgPF

📺 Video: [Excel Upload in SAP RAP, Tested: 10,000 Rows in 2.6 s, 50 Sales Orders in the Background (Part 4)](https://www.youtube.com/watch?v=iyJHdl8ERuM&list=PLI1AhjEkOypk)

Built on top of [Part 3](../part3/README.md).

Part 4 adds no new objects. Two small fixes found while running the app on camera. Replace them over the Part 3 versions.

| # | Object | What changed | Why |
|---|---|---|---|
| [01](src/01_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap) | ZBP_I_OTC_SO_UPLOAD (Local Types) | Error branch of `uploadExcel`: row messages appended **descending**, summary 015 appended **last** | The Fiori Elements message dialog lists the messages in reverse order. Now the user sees "10 error(s) found…" first, then Row 3, 4, … |
| [02](src/02_ZC_OTC_SO_UPLOAD.ddlx.asddlxs) | ZC_OTC_SO_UPLOAD (DDLX) | `@UI.presentationVariant` got `visualizations: [{ type: #AS_LINEITEM }]` | Without it Fiori Elements ignored the sort: the newest orders were at the bottom. Now the newest order is on top. |

Keep `APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.` in the error branch. Without it, Fiori shows
"You can choose 'Upload Sales Orders' to ignore the warnings below" instead of the error dialog (strict handling, HTTP 412).

After activating, press **Ctrl+F5** in the preview (the browser caches the annotations).

## What Part 4 shows (no new objects)
Good file, safe re-upload, partial success (SAP rejects one order, the others stay), bad file with a log in SLG1,
10,000 rows checked online in 2.6 s (DevTools: 2.55 s), 50 orders created in the background in 81 s (orders 368–417, ≈ 1.6 s per order), SBGRFCMON, honest notes.
Partial success on this system: the API (I_SalesOrderTP) only returns RAP_SD_SLS_COMMON 008 "…resolve previous errors";
the real reason (VA01) is V1212 "No pricing procedure could be determined" (T683V) – configuration, not code.

## How to debug a bgPF operation
Set a breakpoint in the operation's `execute` method (ZCL_OTC_SO_UPLOAD_BG_OP) and upload the file: the debugger opens when the bgRFC unit runs (monitor it in **SBGRFCMON**). Inside `create_order`, check `ls_failed` / `ls_reported` after `MODIFY ENTITIES` – the message (T100 key) tells you which message class and number SAP returned.

## Honest notes – before you use this in production
- Same file uploaded again while the first run is still running → both runs pass the duplicate check (add a lock per customer PO).
- One background process per file: all orders run one after another (split very big files, e.g. ~200 orders per process).
- No "finished" message: the user checks the list or SLG1 (a Fiori notification would be the next step).
- The API can hide the real reason (see above); SBGRFCMON shows everyone's units (filter by user).
