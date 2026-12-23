# Part 3 – Create the sales orders in the background with bgPF + an SLG1 log

📺 Video: [Excel Upload in SAP RAP: Create Sales Orders in the Background with bgPF + SLG1 Log (Part 3)](https://www.youtube.com/watch?v=87GWtLMWAtg&list=PLI1AhjEkOypk)

Result of this part: a clean file is **checked online** (Part 2) and the sales orders are then **created in the background** by the background processing framework (bgPF). The user gets "5 rows / 3 orders accepted - created in background. Refresh to see them" within seconds. Every order (created, skipped or failed) is written to an **application log in SLG1**.

Built on top of [Part 2](../part2/README.md): only the new and changed objects are here.

## Why not create the orders inside the RAP action?
- **Timeout:** 1,000 orders in one dialog request means the browser waits until it gives up.
- **All or nothing:** one bad order rolls back all the good ones in the same LUW.
- **Inconsistent orders:** an error after the action (in the save phase) rolls back RAP, but orders that were already committed would stay.

So: **check online, create in the background.** The action only checks the file and prepares the bgPF process. The process is started in the **save phase** with `save_for_execution( )`. If anything fails before the save, RAP rolls back and no background job is left behind.

## The design
1. **Action `uploadExcel`** (behavior pool): parse → convert → check (Part 2). With errors: all errors in the pop-up **and** in a red SLG1 log. Without errors: create the bgPF process (`cl_bgmc_process_factory=>get_default( )->create( )`) with the operation, plus an INFO message if some orders already exist (`count_existing_orders`, message 024).
2. **Saver** (`lsc_zi_otc_so_upload->save`): `save_for_execution( )` for each prepared process.
3. **bgPF operation `ZCL_OTC_SO_UPLOAD_BG_OP`** – **uncontrolled** (`IF_BGMC_OP_SINGLE_TX_UNCONTR`), because we own the COMMIT: one `MODIFY ENTITIES` on `I_SalesOrderTP` + one `COMMIT ENTITIES` **per order**. A bad order is rolled back and logged, the good ones stay. Before creating, a duplicate check skips orders whose customer PO already exists as an uploaded order (PO type `XLSU`), so a re-upload is safe.
4. **Late numbering:** the real sales order number exists only inside `COMMIT ENTITIES BEGIN … END` (`CONVERT KEY OF i_salesordertp`), so message 018 is written there.
5. **Log class `ZCL_OTC_SO_UPLOAD_LOG`**: a thin wrapper around the released API `CL_BALI_LOG` (`add_message`, `add_text`, `add_errors`, `save`). It saves on the **2nd database connection**, so the log survives a rollback and can be saved in the interaction phase.
6. **Access control:** `ZI_OTC_SO_UPLOAD` inherits the conditions of `I_SalesOrder`, and `ZC_OTC_SO_UPLOAD` inherits from `ZI_OTC_SO_UPLOAD` (a projection does not inherit the DCL automatically). The list shows the status columns.

## One-time setup
1. **Application log object** `ZOTC_SO_UPLOAD` with subobject `UPLOAD` (ADT: New → Other ABAP Repository Object → Application Log Object).
2. **bgRFC inbound destination `BGPF`** (T-code `SBGRFCCONF`). It is system-wide and often exists already.
3. **Message class `ZOTC_SO_UPLOAD`** – add these messages:

| No | Text |
|---|---|
| 018 | Order &1 (PO &2): sales order &3 created |
| 019 | Order &1 (PO &2): skipped - already created as sales order &3 |
| 020 | Order &1 (PO &2): not created - see the messages below |
| 021 | Upload finished: &1 created, &2 skipped, &3 failed |
| 022 | &1 rows / &2 orders accepted - created in background. Refresh to see them |
| 023 | Background processing could not be started: &1 |
| 024 | &1 of the &2 orders already exist and will be skipped |

024 is shown as information (the severity is set in the code).

## Create / change and activate in this order
| # | File | Object | ADT type | Change |
|---|---|---|---|---|
| 01 | [01_ZCL_OTC_SO_UPLOAD_LOG.clas.abap](src/01_ZCL_OTC_SO_UPLOAD_LOG.clas.abap) | ZCL_OTC_SO_UPLOAD_LOG | Class | **New.** Wrapper for `CL_BALI_LOG`, saves on the 2nd DB connection |
| 02 | [02_ZCL_OTC_SO_UPLOAD_BG_OP.clas.abap](src/02_ZCL_OTC_SO_UPLOAD_BG_OP.clas.abap) | ZCL_OTC_SO_UPLOAD_BG_OP | Class | **New.** bgPF operation: duplicate check, MODIFY + COMMIT per order, log |
| 03 | [03_ZCL_OTC_SO_UPLOAD_CHECK.clas.abap](src/03_ZCL_OTC_SO_UPLOAD_CHECK.clas.abap) | ZCL_OTC_SO_UPLOAD_CHECK | Class | **Replace.** New `count_existing_orders` (online INFO about duplicates) |
| 04 | [04_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap](src/04_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap) | ZBP_I_OTC_SO_UPLOAD | Class, tab "Local Types" | **Replace.** Errors to SLG1, create the bgPF process, start it in the saver |
| 05 | [05_ZI_OTC_SO_UPLOAD.ddls.asddls](src/05_ZI_OTC_SO_UPLOAD.ddls.asddls) | ZI_OTC_SO_UPLOAD | Data Definition | **Replace.** `#CHECK` + status columns |
| 06 | [06_ZI_OTC_SO_UPLOAD.dcls.asdcls](src/06_ZI_OTC_SO_UPLOAD.dcls.asdcls) | ZI_OTC_SO_UPLOAD | Access Control | **New.** Inherits from `I_SalesOrder` |
| 07 | [07_ZC_OTC_SO_UPLOAD.ddls.asddls](src/07_ZC_OTC_SO_UPLOAD.ddls.asddls) | ZC_OTC_SO_UPLOAD | Data Definition | **Replace.** `#CHECK`, semantic object `SalesOrder`, status columns |
| 08 | [08_ZC_OTC_SO_UPLOAD.dcls.asdcls](src/08_ZC_OTC_SO_UPLOAD.dcls.asdcls) | ZC_OTC_SO_UPLOAD | Access Control | **New.** Inherits from `ZI_OTC_SO_UPLOAD` |
| 09 | [09_ZC_OTC_SO_UPLOAD.ddlx.asddlxs](src/09_ZC_OTC_SO_UPLOAD.ddlx.asddlxs) | ZC_OTC_SO_UPLOAD | Metadata Extension | **Replace.** Status columns |

Activate 05 + 06 together and 07 + 08 together: a view with `#CHECK` and no access control gives an activation warning.

## Adjust to your system
- **DCL:** if activation complains that a field used by `I_SalesOrder`'s access control is missing (for example `SalesOrderType`), add that field to ZI and ZC.
- **Status fields:** `OverallSDProcessStatus`, `OverallDeliveryStatus`, `OverallOrdReltdBillgStatus`. If one doesn't exist on your release, press Ctrl+Space inside `I_SalesOrder`.
- **Navigation** on the sales order number works only in the Fiori launchpad, not in the ADT preview (the preview has no intents).
- **Known limit:** if the same file is uploaded twice in the same second, both runs can pass the duplicate check. A lock per sold-to + customer PO would close that gap.
- A net value of 0.00 means there is no price condition for the material/customer (master data, not code).

## Test
Open each file in [test-files](test-files) in Excel, press Ctrl+S and close it first (XCO can't read a script-generated .xlsx until Excel has saved it once). Change the sales area, sold-to and material to values that work in VA01 on your system.

| # | Do | Expect |
|---|---|---|
| 1 | Upload `part3_good.xlsx` | "5 rows / 3 orders accepted - created in background. Refresh to see them" |
| 2 | Wait a few seconds, refresh | 3 new orders (PO FEST26-101..103) with status columns |
| 3 | SLG1, object `ZOTC_SO_UPLOAD` | 3× "sales order … created" + "Upload finished: 3 created, 0 skipped, 0 failed" |
| 4 | Upload the same file again | accepted + INFO "3 of the 3 orders already exist and will be skipped"; the log shows 3× skipped |
| 5 | Upload `part3_mixed.xlsx` | M2 is created; M1 fails in the background with SAP's own message (order type not defined in that sales area), logged under message 020 |
| 6 | Upload `part2_bad.xlsx` ([Part 2](../part2/test-files)) | pop-up with all errors **and** a red log in SLG1 with the same errors |
| 7 | `SBGRFCMON` | no units hanging in error |

Next: Part 4 – run it for real: re-upload, SAP rejects an order, and a large file.
