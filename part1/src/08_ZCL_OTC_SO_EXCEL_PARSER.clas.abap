"! Reads the sales order upload Excel (.xlsx) with the released XCO XLSX API.
"! Part 1: read only. Conversions (dates, leading zeros) and checks follow in part 2.
CLASS zcl_otc_so_excel_parser DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    " Raw row = Excel template columns A..I, all as text
    TYPES:
      BEGIN OF ty_raw_row,
        order_ref     TYPE string,   " A
        sales_org     TYPE string,   " B
        distr_channel TYPE string,   " C
        division      TYPE string,   " D
        sold_to       TYPE string,   " E
        customer_po   TYPE string,   " F
        delivery_date TYPE string,   " G
        material      TYPE string,   " H
        quantity      TYPE string,   " I
      END OF ty_raw_row,
      tt_raw_rows TYPE STANDARD TABLE OF ty_raw_row WITH EMPTY KEY.

    CONSTANTS gc_msgid TYPE c LENGTH 20 VALUE 'ZOTC_SO_UPLOAD'.   " message class

    "! Read 1st worksheet, columns A..I, from row 2 (row 1 = header). Empty rows removed.
    CLASS-METHODS parse
      IMPORTING iv_file_content    TYPE xstring
      RETURNING VALUE(rt_raw_rows) TYPE tt_raw_rows.
ENDCLASS.


CLASS zcl_otc_so_excel_parser IMPLEMENTATION.

  METHOD parse.
    " 1st worksheet, whatever its name
    DATA(lo_worksheet) = xco_cp_xlsx=>document->for_file_content( iv_file_content = iv_file_content
                           )->read_access( )->get_workbook( )->worksheet->at_position( 1 ).

    " Columns A..I, starting at row 2 (row 1 = header)
    DATA(lo_pattern) = xco_cp_xlsx_selection=>pattern_builder->simple_from_to(
                         )->from_column( xco_cp_xlsx=>coordinate->for_alphabetic_value( 'A' )
                         )->to_column(   xco_cp_xlsx=>coordinate->for_alphabetic_value( 'I' )
                         )->from_row(    xco_cp_xlsx=>coordinate->for_numeric_value( 2 )
                         )->get_pattern( ).

    " Every cell as string → we convert ourselves (part 2)
    lo_worksheet->select( lo_pattern
      )->row_stream(
      )->operation->write_to( REF #( rt_raw_rows )
      )->set_value_transformation( xco_cp_xlsx_read_access=>value_transformation->string_value
      )->if_xco_xlsx_ra_operation~execute( ).

    " Ignore completely empty rows (e.g. formatted but unused rows at the end)
    DELETE rt_raw_rows WHERE table_line IS INITIAL.
  ENDMETHOD.

ENDCLASS.
