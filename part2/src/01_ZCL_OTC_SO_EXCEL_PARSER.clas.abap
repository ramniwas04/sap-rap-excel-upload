"! Reads the sales order upload Excel (.xlsx) with the released XCO XLSX API
"! and converts the raw cell values into typed, internal-format rows.
CLASS zcl_otc_so_excel_parser DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    " Raw row = Excel columns A..I as text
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

    " Converted row = internal SAP format
    TYPES:
      BEGIN OF ty_row,
        row_no        TYPE i,                       " Excel row number (for messages)
        order_ref     TYPE c LENGTH 20,
        sales_org     TYPE c LENGTH 4,
        distr_channel TYPE c LENGTH 2,
        division      TYPE c LENGTH 2,
        sold_to       TYPE c LENGTH 10,
        customer_po   TYPE c LENGTH 35,
        delivery_date TYPE d,
        material      TYPE c LENGTH 40,
        quantity      TYPE p LENGTH 13 DECIMALS 3,
      END OF ty_row,
      tt_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.

    " Error = message class number + variables (full text, translatable, no 50-char cut)
    TYPES:
      BEGIN OF ty_error,
        row_no TYPE i,                 " 0 = file-level error (sorting)
        msgno  TYPE n LENGTH 3,        " numeric, like NUMBER of new_message( )
        v1     TYPE string,
        v2     TYPE string,
        v3     TYPE string,
        v4     TYPE string,
      END OF ty_error,
      tt_errors TYPE STANDARD TABLE OF ty_error WITH EMPTY KEY.

    CONSTANTS gc_msgid    TYPE c LENGTH 20 VALUE 'ZOTC_SO_UPLOAD'.
    CONSTANTS gc_max_rows TYPE i VALUE 10000.

    "! Read 1st worksheet, columns A..I, from row 2 (row 1 = header)
    CLASS-METHODS parse
      IMPORTING iv_file_content    TYPE xstring
      RETURNING VALUE(rt_raw_rows) TYPE tt_raw_rows.

    "! Mandatory checks + conversions (ALPHA, upper case, dates, quantity).
    "! Rows with errors are NOT returned in ET_ROWS; their errors are in ET_ERRORS.
    CLASS-METHODS convert
      IMPORTING it_raw_rows TYPE tt_raw_rows
      EXPORTING et_rows     TYPE tt_rows
                et_errors   TYPE tt_errors.

  PRIVATE SECTION.
    CLASS-METHODS mandatory
      IMPORTING iv_value  TYPE string
                iv_field  TYPE string
                iv_row_no TYPE i
      CHANGING  ct_errors TYPE tt_errors.

    CLASS-METHODS to_date
      IMPORTING iv_value       TYPE string
      RETURNING VALUE(rv_date) TYPE d.
ENDCLASS.


CLASS zcl_otc_so_excel_parser IMPLEMENTATION.

  METHOD parse.
    DATA(lo_worksheet) = xco_cp_xlsx=>document->for_file_content( iv_file_content = iv_file_content
                           )->read_access( )->get_workbook( )->worksheet->at_position( 1 ).

    DATA(lo_pattern) = xco_cp_xlsx_selection=>pattern_builder->simple_from_to(
                         )->from_column( xco_cp_xlsx=>coordinate->for_alphabetic_value( 'A' )
                         )->to_column(   xco_cp_xlsx=>coordinate->for_alphabetic_value( 'I' )
                         )->from_row(    xco_cp_xlsx=>coordinate->for_numeric_value( 2 )
                         )->get_pattern( ).

    lo_worksheet->select( lo_pattern
      )->row_stream(
      )->operation->write_to( REF #( rt_raw_rows )
      )->set_value_transformation( xco_cp_xlsx_read_access=>value_transformation->string_value
      )->if_xco_xlsx_ra_operation~execute( ).
    " empty rows are kept on purpose: table index + 1 = Excel row number
  ENDMETHOD.


  METHOD convert.
    CLEAR: et_rows, et_errors.
    DATA(lv_today) = cl_abap_context_info=>get_system_date( ).

    LOOP AT it_raw_rows INTO DATA(ls_raw).
      DATA(lv_row_no) = sy-tabix + 1.            " +1 because row 1 is the header

      IF ls_raw IS INITIAL.
        CONTINUE.                                " completely empty line
      ENDIF.

      DATA(lv_errors_before) = lines( et_errors ).

      " --- 1) mandatory fields (delivery date is optional: SAP proposes one)
      mandatory( EXPORTING iv_value = ls_raw-order_ref     iv_field = `Order Ref`            iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-sales_org     iv_field = `Sales Org`            iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-distr_channel iv_field = `Distribution Channel` iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-division      iv_field = `Division`             iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-sold_to       iv_field = `Sold-to Party`        iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-customer_po   iv_field = `Customer PO Number`   iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-material      iv_field = `Material`             iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).
      mandatory( EXPORTING iv_value = ls_raw-quantity      iv_field = `Quantity`             iv_row_no = lv_row_no CHANGING ct_errors = et_errors ).

      " --- 2) conversions to internal format
      "     ALPHA = IN: Excel drops leading zeros (5000 → 0000005000, division 0 → 00)
      DATA(ls_row) = VALUE ty_row(
        row_no        = lv_row_no
        order_ref     = to_upper( condense( ls_raw-order_ref ) )
        sales_org     = |{ to_upper( condense( ls_raw-sales_org ) ) ALPHA = IN WIDTH = 4 }|
        distr_channel = |{ to_upper( condense( ls_raw-distr_channel ) ) ALPHA = IN WIDTH = 2 }|
        division      = |{ to_upper( condense( ls_raw-division ) ) ALPHA = IN WIDTH = 2 }|
        sold_to       = |{ condense( ls_raw-sold_to ) ALPHA = IN WIDTH = 10 }|
        customer_po   = condense( ls_raw-customer_po )
        " numeric material numbers are stored with 18 digits in this system (MARA check, 22 Nov 2026)
        material      = |{ to_upper( condense( ls_raw-material ) ) ALPHA = IN WIDTH = 18 }| ).

      " --- 3) quantity
      IF strlen( condense( ls_raw-quantity ) ) > 0.
        TRY.
            ls_row-quantity = condense( ls_raw-quantity ).
            IF ls_row-quantity <= 0.
              APPEND VALUE #( row_no = lv_row_no msgno = '002' v1 = lv_row_no ) TO et_errors.
            ENDIF.
          CATCH cx_sy_conversion_error.
            APPEND VALUE #( row_no = lv_row_no msgno = '003' v1 = lv_row_no v2 = ls_raw-quantity ) TO et_errors.
        ENDTRY.
      ENDIF.

      " --- 4) requested delivery date (optional)
      IF strlen( condense( ls_raw-delivery_date ) ) > 0.
        ls_row-delivery_date = to_date( ls_raw-delivery_date ).
        IF ls_row-delivery_date IS INITIAL.
          APPEND VALUE #( row_no = lv_row_no msgno = '004' v1 = lv_row_no v2 = ls_raw-delivery_date ) TO et_errors.
        ELSEIF ls_row-delivery_date < lv_today.
          APPEND VALUE #( row_no = lv_row_no msgno = '005' v1 = lv_row_no v2 = |{ ls_row-delivery_date DATE = ISO }| ) TO et_errors.
        ENDIF.
      ENDIF.

      " only error-free rows continue to the master data checks
      IF lines( et_errors ) = lv_errors_before.
        APPEND ls_row TO et_rows.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD mandatory.
    IF strlen( condense( iv_value ) ) = 0.
      APPEND VALUE #( row_no = iv_row_no msgno = '001' v1 = iv_row_no v2 = iv_field ) TO ct_errors.
    ENDIF.
  ENDMETHOD.


  METHOD to_date.
    DATA(lv_text) = condense( iv_value ).

    IF strlen( lv_text ) = 10 AND lv_text+2(1) = '.' AND lv_text+5(1) = '.'.
      " DD.MM.YYYY (typed as text)
      rv_date = |{ lv_text+6(4) }{ lv_text+3(2) }{ lv_text(2) }|.
    ELSEIF strlen( lv_text ) = 10 AND lv_text+4(1) = '-' AND lv_text+7(1) = '-'.
      " YYYY-MM-DD
      rv_date = |{ lv_text(4) }{ lv_text+5(2) }{ lv_text+8(2) }|.
    ELSEIF lv_text CO '0123456789.'.
      " Excel date cell: serial number = days since 30.12.1899 (e.g. 46361)
      SPLIT lv_text AT '.' INTO DATA(lv_days) DATA(lv_fraction) ##NEEDED.
      IF strlen( lv_days ) BETWEEN 1 AND 6.
        rv_date = CONV d( '18991230' ) + CONV i( lv_days ).
      ENDIF.
    ENDIF.

    " impossible calendar dates (e.g. 31.02.2027) convert to 0 → treat as invalid
    IF rv_date IS NOT INITIAL AND CONV i( rv_date ) = 0.
      CLEAR rv_date.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
