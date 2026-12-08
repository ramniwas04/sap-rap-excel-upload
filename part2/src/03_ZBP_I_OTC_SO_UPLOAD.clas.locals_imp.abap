" Behavior pool ZBP_I_OTC_SO_UPLOAD – tab "Local Types" (part 2: read → convert → check ALL rows)
" Note: keys / result / failed / reported keep their RAP framework names (no prefix).

CLASS lhc_salesorder DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    CONSTANTS gc_max_messages TYPE i VALUE 100.   " more errors → part 3 writes all of them to the log

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR SalesOrder RESULT result.

    METHODS read FOR READ
      IMPORTING keys FOR READ SalesOrder RESULT result.

    METHODS lock FOR LOCK
      IMPORTING keys FOR LOCK SalesOrder.

    METHODS uploadexcel FOR MODIFY
      IMPORTING keys FOR ACTION SalesOrder~uploadExcel.
ENDCLASS.


CLASS lhc_salesorder IMPLEMENTATION.

  METHOD get_global_authorizations.
    IF requested_authorizations-%action-uploadexcel = if_abap_behv=>mk-on.
      result-%action-uploadexcel = if_abap_behv=>auth-allowed.
    ENDIF.
  ENDMETHOD.

  METHOD read.
  ENDMETHOD.

  METHOD lock.
  ENDMETHOD.

  METHOD uploadexcel.
    DATA lt_raw_rows TYPE zcl_otc_so_excel_parser=>tt_raw_rows.
    DATA lt_rows     TYPE zcl_otc_so_excel_parser=>tt_rows.
    DATA lt_errors   TYPE zcl_otc_so_excel_parser=>tt_errors.

    LOOP AT keys INTO DATA(ls_key).
      CLEAR: lt_raw_rows, lt_rows, lt_errors.

      DATA(ls_file) = ls_key-%param-_file.
      DATA(lv_note) = ls_key-%param-uploadnote.

      " --- 0) file present? (safety net – the UI should prevent this)
      IF ls_file-attachment IS INITIAL.
        APPEND VALUE #( msgno = '011' ) TO lt_errors.
      ENDIF.

      " --- 1) read the file
      IF lt_errors IS INITIAL.
        TRY.
            lt_raw_rows = zcl_otc_so_excel_parser=>parse( ls_file-attachment ).
          CATCH cx_root.
            APPEND VALUE #( msgno = '012' ) TO lt_errors.
        ENDTRY.
      ENDIF.

      " --- 2) convert + 3) check ALL rows (never stop at the first error)
      IF lt_errors IS INITIAL.
        zcl_otc_so_excel_parser=>convert( EXPORTING it_raw_rows = lt_raw_rows
                                          IMPORTING et_rows     = lt_rows
                                                    et_errors   = lt_errors ).

        IF lt_rows IS INITIAL AND lt_errors IS INITIAL.
          APPEND VALUE #( msgno = '013' ) TO lt_errors.
        ELSEIF lines( lt_rows ) + lines( lt_errors ) > zcl_otc_so_excel_parser=>gc_max_rows.
          lt_errors = VALUE #( ( msgno = '014' v1 = zcl_otc_so_excel_parser=>gc_max_rows ) ).
        ELSE.
          APPEND LINES OF zcl_otc_so_upload_check=>check( lt_rows ) TO lt_errors.
          SORT lt_errors BY row_no.
        ENDIF.
      ENDIF.

      " --- errors: show ALL of them (up to 100), upload nothing
      IF lt_errors IS NOT INITIAL.
        APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.

        " summary first
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                            number   = '015'
                                            severity = if_abap_behv_message=>severity-error
                                            v1       = lines( lt_errors ) ) )
               TO reported-salesorder.

        " then one message per error (message class = full text, translatable, no 50-character cut)
        LOOP AT lt_errors INTO DATA(ls_error) TO gc_max_messages.
          APPEND VALUE #( %cid = ls_key-%cid
                          %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                              number   = ls_error-msgno
                                              severity = if_abap_behv_message=>severity-error
                                              v1       = ls_error-v1
                                              v2       = ls_error-v2
                                              v3       = ls_error-v3
                                              v4       = ls_error-v4 ) )
                 TO reported-salesorder.
        ENDLOOP.
        CONTINUE.
      ENDIF.

      " --- all good (part 3: start background processing here)
      DATA(lv_order_count) = lines( VALUE string_table( FOR GROUPS lv_order_ref OF ls_r IN lt_rows
                                                        GROUP BY ls_r-order_ref ( CONV string( lv_order_ref ) ) ) ).

      APPEND VALUE #( %cid = ls_key-%cid
                      %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                          number   = '017'
                                          severity = if_abap_behv_message=>severity-success
                                          v1       = lines( lt_rows )
                                          v2       = lv_order_count
                                          v3       = lv_note ) )
             TO reported-salesorder.

    ENDLOOP.
  ENDMETHOD.

ENDCLASS.


CLASS lsc_zi_otc_so_upload DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS finalize          REDEFINITION.
    METHODS check_before_save REDEFINITION.
    METHODS save              REDEFINITION.
    METHODS cleanup           REDEFINITION.
    METHODS cleanup_finalize  REDEFINITION.
ENDCLASS.


CLASS lsc_zi_otc_so_upload IMPLEMENTATION.
  METHOD finalize.          ENDMETHOD.
  METHOD check_before_save. ENDMETHOD.
  METHOD save.              ENDMETHOD.   " part 3: register the bgPF process here
  METHOD cleanup.           ENDMETHOD.
  METHOD cleanup_finalize.  ENDMETHOD.
ENDCLASS.
