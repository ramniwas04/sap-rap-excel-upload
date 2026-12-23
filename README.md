# Excel Upload in SAP RAP – Upload Sales Orders the Clean Core Way

Source code for the YouTube series **"Excel Upload in SAP RAP"** by SAP Technomaniac.

**How do you upload Excel in SAP RAP?** Use a **static action with a file parameter** (a deep parameter on an abstract entity with `@Semantics.largeObject`). Fiori Elements shows a file picker in the action dialog, so you need **no UI5 code**. Read the file in ABAP with the released API **`XCO_CP_XLSX`**, and create real sales orders through SAP's released business object **`I_SalesOrderTP`** with EML (`MODIFY ENTITIES`). No Z table, no BAPI, no `GUI_UPLOAD`.

Scenario: a sales team receives pre-orders from distributors as Excel files (one row = one order item). Instead of typing hundreds of lines into VA01, the user uploads the file and each order becomes a real sales order.

## The series

| Part | Video | Code | What you build |
|---|---|---|---|
| 1 | [Excel Upload in SAP RAP: Upload Sales Orders with No UI5 Code (Part 1)](https://www.youtube.com/watch?v=CyTszcKF5XA&list=PLI1AhjEkOypk) | [part1/](part1/) | Console test with `I_SalesOrderTP`, abstract entities with a file parameter, root view on `I_SalesOrder` filtered by PO type XLSU, unmanaged BO with a static action, file picker without UI5 code, reading the rows with `XCO_CP_XLSX` |
| 2 | [Excel Upload in SAP RAP: Validate Every Row and Show All Errors at Once (Part 2)](https://www.youtube.com/watch?v=N8AbrPvT1pQ&list=PLI1AhjEkOypk) | [part2/](part2/) | Convert and check **all** rows at once: Excel traps (leading zeros, serial dates, OR vs TA), bulk SELECTs, row-level error messages |
| 3 | [Excel Upload in SAP RAP: Create Sales Orders in the Background with bgPF + SLG1 Log (Part 3)](https://www.youtube.com/watch?v=87GWtLMWAtg&list=PLI1AhjEkOypk) | [part3/](part3/) | Check online, create in the background: uncontrolled bgPF operation started in the save phase, one MODIFY + COMMIT per order on `I_SalesOrderTP`, duplicate check for safe re-uploads, SLG1 application log with `CL_BALI_LOG`, access control inherited from `I_SalesOrder` |
| 4 | [Excel Upload in SAP RAP, Tested: 10,000 Rows in 2.6 s, 50 Sales Orders in the Background (Part 4)](https://www.youtube.com/watch?v=iyJHdl8ERuM&list=PLI1AhjEkOypk) | [part4/](part4/) | Run it for real: good file, safe re-upload, one order fails (debug bgPF; the real reason V1212 in VA01), bad file in SLG1, 10,000 rows checked in 2.6 s, 50 orders in 81 s, honest notes + two small fixes |

Each part folder contains only the objects that are **new or changed** in that part. Build part 1 first, then apply part 2, part 3 and part 4, and your system matches each video.

📝 Companion blog on SAP Community: [Excel upload in SAP RAP without UI5, Z table or BAPI](https://community.sap.com/t5/technology-blog-posts-by-members/excel-upload-in-sap-rap-without-ui5-z-table-or-bapi-check-online-create/ba-p/14545529)

## Slides and test files
- 📑 All slides of the series (PDF, 16 pages): [slides/Excel_Upload_in_SAP_RAP_All_Slides.pdf](slides/Excel_Upload_in_SAP_RAP_All_Slides.pdf)
- 🧪 Test Excel files are in each part's `test-files/` folder. [TEST_DATA.md](TEST_DATA.md) lists what each file should give (rows, orders, expected errors).

## System used in the videos
- SAP S/4HANA 2025 on-premise (ABAP Platform 2025, SAPUI5 1.136)
- Eclipse ADT
- All SAP objects used are released APIs (`I_SalesOrderTP`, `I_SalesOrder`, `I_CustomerSalesArea`, `I_Product`, `XCO_CP_XLSX`, `CL_ABAP_CONTEXT_INFO`, and from Part 3 `CL_BGMC_PROCESS_FACTORY`, `CL_BALI_LOG`), so the code also works in an ABAP for Cloud Development package.

## How to use
1. Create a package (the videos use `ZOTC_SO_UPLOAD`) and the message class `ZOTC_SO_UPLOAD` (texts are in each part's README).
2. Create the objects in the order of the numbered files in `partN/src/` and paste the source.
3. Adapt the sales area, customer and material values in the console test class to your system.
4. Open each test Excel file in Excel and save it once before uploading (see the note in part 1).

## Questions
- 📺 YouTube: [SAP Technomaniac](https://www.youtube.com/@SAPTECHNOMANIAC)
- 💬 LinkedIn: [Ram Niwas](https://www.linkedin.com/in/ram-niwas-04/)
- 💼 Project help: [Topmate](https://topmate.io/ram_niwas04)

If this helped you, give the repository a ⭐ so other SAP developers can find it.

## Licence
[MIT](LICENSE)
