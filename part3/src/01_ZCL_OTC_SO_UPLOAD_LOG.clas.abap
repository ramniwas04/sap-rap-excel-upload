"! Thin wrapper around the released application log API (CL_BALI_*).
"! One instance = one log in SLG1 / F1487 (object ZOTC_SO_UPLOAD, subobject UPLOAD).
"! Logging must never break the business process → all BALI exceptions are caught here.
CLASS zcl_otc_so_upload_log DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    CONSTANTS gc_object    TYPE c LENGTH 20 VALUE 'ZOTC_SO_UPLOAD'.
    CONSTANTS gc_subobject TYPE c LENGTH 20 VALUE 'UPLOAD'.

    "! iv_external_id = what the user sees as log title (upload description or file name)
    METHODS constructor
      IMPORTING iv_external_id TYPE string.

    "! Message from message class ZOTC_SO_UPLOAD
    METHODS add_message
      IMPORTING iv_severity TYPE c
                iv_msgno    TYPE n
                iv_v1       TYPE string OPTIONAL
                iv_v2       TYPE string OPTIONAL
                iv_v3       TYPE string OPTIONAL
                iv_v4       TYPE string OPTIONAL.

    "! Free text, e.g. a message returned by I_SalesOrderTP
    METHODS add_text
      IMPORTING iv_severity TYPE c
                iv_text     TYPE string.

    "! All row errors of the online check
    METHODS add_errors
      IMPORTING it_errors TYPE zcl_otc_so_excel_parser=>tt_errors.

    "! Save on a 2nd DB connection: works in the RAP interaction phase AND after a rollback
    METHODS save.

  PRIVATE SECTION.
    DATA go_log TYPE REF TO if_bali_log.
ENDCLASS.


CLASS zcl_otc_so_upload_log IMPLEMENTATION.

  METHOD constructor.
    TRY.
        go_log = cl_bali_log=>create_with_header(
                   header = cl_bali_header_setter=>create( object      = gc_object
                                                           subobject   = gc_subobject
                                                           external_id = substring( val = iv_external_id len = nmin( val1 = strlen( iv_external_id ) val2 = 100 ) ) ) ).
      CATCH cx_bali_runtime.
        CLEAR go_log.        " no log possible – the upload itself continues
    ENDTRY.
  ENDMETHOD.


  METHOD add_message.
    IF go_log IS NOT BOUND.
      RETURN.
    ENDIF.
    TRY.
        go_log->add_item( item = cl_bali_message_setter=>create( severity   = iv_severity
                                                                 id         = zcl_otc_so_excel_parser=>gc_msgid
                                                                 number     = iv_msgno
                                                                 variable_1 = CONV #( iv_v1 )
                                                                 variable_2 = CONV #( iv_v2 )
                                                                 variable_3 = CONV #( iv_v3 )
                                                                 variable_4 = CONV #( iv_v4 ) ) ).
      CATCH cx_bali_runtime ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.


  METHOD add_text.
    IF go_log IS NOT BOUND.
      RETURN.
    ENDIF.
    TRY.
        go_log->add_item( item = cl_bali_free_text_setter=>create(
                                   severity = iv_severity
                                   text     = substring( val = iv_text len = nmin( val1 = strlen( iv_text ) val2 = 200 ) ) ) ).
      CATCH cx_bali_runtime ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.


  METHOD add_errors.
    LOOP AT it_errors INTO DATA(ls_error).
      " Messages 001-014: the row errors from the online check, e.g. 008 "Row &1: Sold-to &2 does not exist or has no sales data"
      add_message( iv_severity = if_bali_constants=>c_severity_error
                   iv_msgno    = ls_error-msgno
                   iv_v1       = ls_error-v1
                   iv_v2       = ls_error-v2
                   iv_v3       = ls_error-v3
                   iv_v4       = ls_error-v4 ).
    ENDLOOP.
  ENDMETHOD.


  METHOD save.
    IF go_log IS NOT BOUND.
      RETURN.
    ENDIF.
    TRY.
        cl_bali_log_db=>get_instance( )->save_log( log                   = go_log
                                                  use_2nd_db_connection = abap_true ).
      CATCH cx_bali_runtime ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.

ENDCLASS.
