" Behavior pool ZBP_I_OTC_SO_UPLOAD – tab "Local Types" (part 3: check online → create in background)
" Note: keys / result / failed / reported keep their RAP framework names (no prefix).

"! Buffer between interaction phase (action) and save phase (saver):
"! bgPF processes may only be started in the save phase.
CLASS lcl_buffer DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-DATA st_processes TYPE STANDARD TABLE OF REF TO if_bgmc_process_single_op WITH EMPTY KEY.
ENDCLASS.


CLASS lhc_salesorder DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    CONSTANTS gc_max_messages TYPE i VALUE 100.   " all errors are in the log anyway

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

      " log title: upload description, otherwise the file name
      DATA(lv_upload_name) = COND string( WHEN lv_note IS NOT INITIAL THEN |{ lv_note }|
                                          ELSE |{ ls_file-filename }| ).

      " --- 0) file present? (safety net – the UI should prevent this)
      IF ls_file-attachment IS INITIAL.
        " Message 011: "Please select an Excel file (.xlsx)"
        APPEND VALUE #( msgno = '011' ) TO lt_errors.
      ENDIF.

      " --- 1) read the file
      IF lt_errors IS INITIAL.
        TRY.
            lt_raw_rows = zcl_otc_so_excel_parser=>parse( ls_file-attachment ).
          CATCH cx_root.
            " Message 012: "File could not be read. Open it in Excel, save as .xlsx, upload again"
            APPEND VALUE #( msgno = '012' ) TO lt_errors.
        ENDTRY.
      ENDIF.

      " --- 2) convert + 3) check ALL rows
      IF lt_errors IS INITIAL.
        zcl_otc_so_excel_parser=>convert( EXPORTING it_raw_rows = lt_raw_rows
                                          IMPORTING et_rows     = lt_rows
                                                    et_errors   = lt_errors ).

        IF lt_rows IS INITIAL AND lt_errors IS INITIAL.
          " Message 013: "The file contains no data rows"
          APPEND VALUE #( msgno = '013' ) TO lt_errors.
        ELSEIF lines( lt_rows ) + lines( lt_errors ) > zcl_otc_so_excel_parser=>gc_max_rows.
          " Message 014: "Too many rows: maximum &1 per file"
          lt_errors = VALUE #( ( msgno = '014' v1 = zcl_otc_so_excel_parser=>gc_max_rows ) ).
        ELSE.
          APPEND LINES OF zcl_otc_so_upload_check=>check( lt_rows ) TO lt_errors.
          SORT lt_errors BY row_no.
        ENDIF.
      ENDIF.

      " --- errors: log them (2nd DB connection survives the rollback), show them, upload nothing
      IF lt_errors IS NOT INITIAL.
        DATA(lo_log) = NEW zcl_otc_so_upload_log( lv_upload_name ).
        " Message 015: "&1 error(s) found - nothing was uploaded. Fix the file and upload again"
        lo_log->add_message( iv_severity = if_bali_constants=>c_severity_error
                             iv_msgno    = '015'
                             iv_v1       = |{ lines( lt_errors ) }| ).
        lo_log->add_errors( lt_errors ).
        lo_log->save( ).

        APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.
        " UI5 lists the messages in reverse order → append the rows from last to first
        " and the summary at the end, so the user sees the summary and row 3 on top
        DATA(lt_show) = lt_errors.
        IF lines( lt_show ) > gc_max_messages.
          DELETE lt_show FROM gc_max_messages + 1.
        ENDIF.
        SORT lt_show STABLE BY row_no DESCENDING.

        LOOP AT lt_show INTO DATA(ls_error).
          " Messages 001-014: the row errors collected above, e.g. 008 "Row &1: Sold-to &2 does not exist or has no sales data"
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

        " Message 015: "&1 error(s) found - nothing was uploaded. Fix the file and upload again"
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                            number   = '015'
                                            severity = if_abap_behv_message=>severity-error
                                            v1       = lines( lt_errors ) ) )
               TO reported-salesorder.
        CONTINUE.
      ENDIF.

      " --- all checks passed: prepare the background process (started in the saver)
      DATA(lv_order_count) = lines( VALUE string_table( FOR GROUPS lv_order_ref OF ls_r IN lt_rows
                                                        GROUP BY ls_r-order_ref ( CONV string( lv_order_ref ) ) ) ).
      TRY.
          DATA(lo_process) = cl_bgmc_process_factory=>get_default( )->create( ).
          lo_process->set_name( |Sales order upload: { lv_upload_name }| ).
          lo_process->set_operation_tx_uncontrolled(
            NEW zcl_otc_so_upload_bg_op( it_rows = lt_rows iv_upload_name = lv_upload_name ) ).
          APPEND lo_process TO lcl_buffer=>st_processes.

          " Message 022: "&1 rows / &2 orders accepted - created in background. Refresh to see them"
          APPEND VALUE #( %cid = ls_key-%cid
                          %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                              number   = '022'
                                              severity = if_abap_behv_message=>severity-success
                                              v1       = lines( lt_rows )
                                              v2       = lv_order_count ) )
                 TO reported-salesorder.

          " info (not an error): re-upload of the same file is safe – existing orders are skipped
          DATA(lv_existing_count) = zcl_otc_so_upload_check=>count_existing_orders( lt_rows ).
          IF lv_existing_count > 0.
            " Message 024: "&1 of the &2 orders already exist and will be skipped"
            APPEND VALUE #( %cid = ls_key-%cid
                            %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                                number   = '024'
                                                severity = if_abap_behv_message=>severity-information
                                                v1       = lv_existing_count
                                                v2       = lv_order_count ) )
                   TO reported-salesorder.
          ENDIF.

        CATCH cx_bgmc INTO DATA(lx_bgmc).
          APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.
          " Message 023: "Background processing could not be started: &1"
          APPEND VALUE #( %cid = ls_key-%cid
                          %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                              number   = '023'
                                              severity = if_abap_behv_message=>severity-error
                                              v1       = lx_bgmc->get_text( ) ) )
                 TO reported-salesorder.
      ENDTRY.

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

  METHOD finalize.
  ENDMETHOD.

  METHOD check_before_save.
  ENDMETHOD.

  METHOD save.
    " bgPF: register the process in the save phase → it only starts if this request commits
    LOOP AT lcl_buffer=>st_processes INTO DATA(lo_process).
      TRY.
          lo_process->save_for_execution( ).
        CATCH cx_bgmc INTO DATA(lx_bgmc).
          " no messages possible in the save phase → write it to the log
          DATA(lo_log) = NEW zcl_otc_so_upload_log( `Background start failed` ).
          " Message 023: "Background processing could not be started: &1"
          lo_log->add_message( iv_severity = if_bali_constants=>c_severity_error
                               iv_msgno    = '023'
                               iv_v1       = lx_bgmc->get_text( ) ).
          lo_log->save( ).
      ENDTRY.
    ENDLOOP.
  ENDMETHOD.

  METHOD cleanup.
    CLEAR lcl_buffer=>st_processes.
  ENDMETHOD.

  METHOD cleanup_finalize.
    CLEAR lcl_buffer=>st_processes.
  ENDMETHOD.

ENDCLASS.
