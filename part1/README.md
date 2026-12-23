# Part 1 – Design + file upload without UI5 code

📺 Video: [Excel Upload in SAP RAP: Upload Sales Orders with No UI5 Code, Clean Core (Part 1)](https://www.youtube.com/watch?v=CyTszcKF5XA&list=PLI1AhjEkOypk)

Result of this part: a Fiori Elements list of sales orders with an **Upload Sales Orders** button. The button opens a dialog with a file picker (no UI5 code). The action reads the Excel file with `XCO_CP_XLSX` and reports **"5 rows read from part1_demo.xlsx"**. Creating the orders from the file comes in Part 3; here a console class proves that `I_SalesOrderTP` can create an order.

## Before you start
- Package: the video uses `ZOTC_SO_UPLOAD`. Only released APIs are used, so a Standard ABAP or an ABAP for Cloud Development package both work.
- Message class `ZOTC_SO_UPLOAD` with these messages:

| No | Text |
|---|---|
| 011 | Please select an Excel file (.xlsx) |
| 012 | File could not be read. Open it in Excel, save as .xlsx, upload again |
| 016 | &1 rows read from &2 |

## Create and activate in this order
| # | File | Object | ADT type | Note |
|---|---|---|---|---|
| 01 | [01_ZCL_OTC_SO_EML_TEST.clas.abap](src/01_ZCL_OTC_SO_EML_TEST.clas.abap) | ZCL_OTC_SO_EML_TEST | Class | Run with F9 → creates 1 sales order (PO EML-TEST-hhmmss). **Change the sales area, sold-to and material to values that work in VA01 on your system.** |
| 02 | [02_ZD_OTC_SO_UPLOAD_FILE.ddls.asddls](src/02_ZD_OTC_SO_UPLOAD_FILE.ddls.asddls) | ZD_OTC_SO_UPLOAD_FILE | Data Definition (abstract entity) | Activate 02 and 03 together (they point at each other) |
| 03 | [03_ZD_OTC_SO_UPLOAD_PARAM.ddls.asddls](src/03_ZD_OTC_SO_UPLOAD_PARAM.ddls.asddls) | ZD_OTC_SO_UPLOAD_PARAM | Data Definition (root abstract entity) | |
| 04 | [04_ZD_OTC_SO_UPLOAD_PARAM.bdef.asbdef](src/04_ZD_OTC_SO_UPLOAD_PARAM.bdef.asbdef) | ZD_OTC_SO_UPLOAD_PARAM | Behavior Definition (abstract) | Makes the file mandatory |
| 05 | [05_ZI_OTC_SO_UPLOAD.ddls.asddls](src/05_ZI_OTC_SO_UPLOAD.ddls.asddls) | ZI_OTC_SO_UPLOAD | Data Definition (root view entity on I_SalesOrder) | Filtered by PO type XLSU, so no Z table |
| 06 | [06_ZC_OTC_SO_UPLOAD.ddls.asddls](src/06_ZC_OTC_SO_UPLOAD.ddls.asddls) | ZC_OTC_SO_UPLOAD | Data Definition (projection) | |
| 07 | [07_ZC_OTC_SO_UPLOAD.ddlx.asddlxs](src/07_ZC_OTC_SO_UPLOAD.ddlx.asddlxs) | ZC_OTC_SO_UPLOAD | Metadata Extension | `#FOR_ACTION` = the Upload button |
| 08 | [08_ZCL_OTC_SO_EXCEL_PARSER.clas.abap](src/08_ZCL_OTC_SO_EXCEL_PARSER.clas.abap) | ZCL_OTC_SO_EXCEL_PARSER | Class | Reads the rows as strings (conversion comes in Part 2) |
| 09 | [09_ZI_OTC_SO_UPLOAD.bdef.asbdef](src/09_ZI_OTC_SO_UPLOAD.bdef.asbdef) | ZI_OTC_SO_UPLOAD | Behavior Definition (unmanaged) | Ctrl+1 on the header → create ZBP_I_OTC_SO_UPLOAD |
| 10 | [10_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap](src/10_ZBP_I_OTC_SO_UPLOAD.clas.locals_imp.abap) | ZBP_I_OTC_SO_UPLOAD | Class, tab "Local Types" | The upload action |
| 11 | [11_ZC_OTC_SO_UPLOAD.bdef.asbdef](src/11_ZC_OTC_SO_UPLOAD.bdef.asbdef) | ZC_OTC_SO_UPLOAD | Behavior Definition (projection) | |
| 12 | [12_ZUI_OTC_SO_UPLOAD.srvd.asrvd](src/12_ZUI_OTC_SO_UPLOAD.srvd.asrvd) | ZUI_OTC_SO_UPLOAD | Service Definition | |
| 13 | – | ZUI_OTC_SO_UPLOAD_O4 | Service Binding, OData V4 - UI | Publish (on-premise: check the service in /IWFND/V4_ADMIN), then Preview |

## Test
1. Open [test-files/part1_demo.xlsx](test-files/part1_demo.xlsx) in Excel, press Ctrl+S and close it. **XCO can't read an .xlsx that a script generated until Excel has saved it once.**
2. In the preview: Upload Sales Orders → choose the file → Upload → message "5 rows read from part1_demo.xlsx".
3. Upload a non-Excel file → message 012.
4. Known UI5 behaviour: always pick a file before you click Upload.

Excel columns A–I (row 1 = header, one row = one item; rows with the same Order Ref become one order): Order Ref, Sales Org, Distribution Channel, Division, Sold-to Party, Customer PO Number, Requested Delivery Date, Material, Quantity.

Next: [Part 2 – real-world validations](../part2/README.md) ([video](https://www.youtube.com/watch?v=N8AbrPvT1pQ&list=PLI1AhjEkOypk)).
