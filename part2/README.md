# Part 2 – Real-world validations: check every row, show all errors at once

📺 Video: [Excel Upload in SAP RAP: Validate Every Row and Show All Errors at Once (Part 2)](https://www.youtube.com/watch?v=N8AbrPvT1pQ&list=PLI1AhjEkOypk)

Result of this part: the **Upload Sales Orders** action no longer accepts a bad file. Every row is converted and checked first, and **all** errors come back together in one pop-up, each with its Excel row number. Nothing is created until the whole file is clean. If the file is clean, you get "5 rows / 3 orders passed all checks". The orders themselves are created in the background in Part 3.

Built on top of [Part 1](../part1/README.md): only the new and changed objects are here.

## The design: convert → check → report
1. **Convert** (`ZCL_OTC_SO_EXCEL_PARSER=>convert`), row by row, with no database access: mandatory fields, leading zeros (`ALPHA = IN` with `WIDTH`), upper case, dates (Excel serial number, `DD.MM.YYYY` or `YYYY-MM-DD`), and quantity as a number > 0. Empty rows are **kept**, so index + 1 = the Excel row number.
2. **Check** (`ZCL_OTC_SO_UPLOAD_CHECK`), across all rows: the same header for every row of an order, 1 customer PO = 1 order, and sold-to / sales area / material, each with **one bulk SELECT per released CDS view** (`I_CustomerSalesArea`, `I_Product`) and never a SELECT per row. If the table is empty, it returns early, because `FOR ALL ENTRIES` with an empty table selects everything.
3. **Report** (behavior pool): every error becomes a row-level message from message class `ZOTC_SO_UPLOAD`. Message 015 gives the summary. It is all or nothing. At most `gc_max_messages` (100) are shown in the pop-up, and the Part 3 log keeps all of them.

## Message class ZOTC_SO_UPLOAD – add these messages
| No | Text |
|---|---|
| 001 | Row &1: &2 is missing |
| 002 | Row &1: Quantity must be greater than 0 |
| 003 | Row &1: Quantity '&2' is not a number (use . as decimal separator) |
| 004 | Row &1: Delivery date '&2' is not valid (use DD.MM.YYYY) |
| 005 | Row &1: Delivery date &2 is in the past |
| 006 | Row &1: Order &2 header differs from row &3 (area/sold-to/PO/date) |
| 007 | Row &1: Customer PO &2 already used for order &3 (1 PO = 1 order) |
| 008 | Row &1: Sold-to &2 does not exist or has no sales data |
| 009 | Row &1: Sold-to &2 is not set up for sales area &3 |
| 010 | Row &1: Material &2 does not exist |
| 013 | The file contains no data rows |
| 014 | Too many rows: maximum &1 per file |
| 015 | &1 error(s) found - nothing was uploaded. Fix the file and upload again |
| 017 | &1 rows / &2 orders passed all checks &3 |

(011, 012 and 016 come from Part 1.)

## Change and activate in this order
| # | File | Object | ADT type | Change |
|---|---|---|---|---|
| 01 | [01_ZCL_OTC_SO_EXCEL_PARSER.clas.abap](src/01_ZCL_OTC_SO_EXCEL_PARSER.clas.abap) | ZCL_OTC_SO_EXCEL_PARSER | Class | **Replace.** `parse` now keeps empty rows; new `convert` method; `gc_max_rows` = 10,000 (our own design limit, not an SAP limit) |
| 02 | [02_ZCL_OTC_SO_UPLOAD_CHECK.clas.abap](src/02_ZCL_OTC_SO_UPLOAD_CHECK.clas.abap) | ZCL_OTC_SO_UPLOAD_CHECK | Class | **New.** Order consistency, 1 PO = 1 order, bulk master-data checks |
| 03 | [03_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap](src/03_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap) | ZBP_I_OTC_SO_UPLOAD | Class, tab "Local Types" | **Replace.** read → convert → check → show ALL errors |

## Adjust to your system
- **Material length:** the code uses `ALPHA = IN WIDTH = 18`, because material numbers have 18 digits on the demo system. In S/4HANA a material number can have up to **40** characters, so use your system's length.
- **Delivery date:** an empty date is allowed (SAP proposes one). An invalid date gives message 004, and a date in the past gives 005.
- **Row limit:** in a real project, make `gc_max_rows` configurable.
- The order type (TA) is not in the Excel. Users know it as "OR", but EML needs the internal value "TA".

## Test
1. Open each file in [test-files](test-files) in Excel, press Ctrl+S and close it. **XCO can't read an .xlsx that a script generated until Excel has saved it once.**
2. Upload `part2_good.xlsx` → "5 rows / 3 orders passed all checks". Row 5's "boreHEAD" becomes upper case, so it is not an error.
3. Upload `part2_bad.xlsx` → "10 error(s) found - nothing was uploaded", with one error on each of rows 3–12:

| Row | Error |
|---|---|
| 3 | Quantity must be greater than 0 |
| 4 | Sold-to 9999999999 does not exist or has no sales data |
| 5 | Material NOSUCHMATERIAL does not exist |
| 6 | Delivery date '31.02.2027' is not valid |
| 7 | Customer PO PO-B1 already used for order B1 |
| 8 | Customer PO Number is missing |
| 9 | Order B1 header differs from row 2 |
| 10 | Sold-to is not set up for sales area US10/10/00 (Excel shows division 00 as 0, and ALPHA turns it back into 00) |
| 11 | Delivery date 2020-01-01 is in the past |
| 12 | Quantity 'abc' is not a number |

4. Known UI5 1.136 behaviour: always pick a file before you click Upload.

The sold-to, sales area and material in the test files are from the demo system. Change them to values that work in VA01 on your system.

Next: Part 3 – create the orders in the background (up to 10,000 rows) with a log in SLG1.
