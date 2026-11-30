" Behavior pool ZBP_I_OTC_SO_UPLOAD – tab "Local Types" (part 1: read the file only)
" Create the class via quick fix (Ctrl+1 on the BDEF header), then replace this tab.
" Note: keys / result / failed / reported keep their RAP framework names (no prefix).

CLASS lhc_salesorder DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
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
    " Allowed here. I_SalesOrderTP checks the real SD authorizations when the order is created.
    IF requested_authorizations-%action-uploadexcel = if_abap_behv=>mk-on.
      result-%action-uploadexcel = if_abap_behv=>auth-allowed.
    ENDIF.
  ENDMETHOD.

  METHOD read.
    " Not needed: the list is read via the CDS query, not via EML.
  ENDMETHOD.

  METHOD lock.
    " Not needed: we never change our own instances (static action only).
  ENDMETHOD.

  METHOD uploadexcel.
    LOOP AT keys INTO DATA(ls_key).

      DATA(ls_file) = ls_key-%param-_file.

      " No file chosen (safety net – see the known UI5 behaviour)
      IF ls_file-attachment IS INITIAL.
        APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                            number   = '011'
                                            severity = if_abap_behv_message=>severity-error ) )
               TO reported-salesorder.
        CONTINUE.
      ENDIF.

      TRY.
          DATA(lt_raw_rows) = zcl_otc_so_excel_parser=>parse( ls_file-attachment ).

          " Part 1 result: only report what was read
          APPEND VALUE #( %cid = ls_key-%cid
                          %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                              number   = '016'
                                              severity = if_abap_behv_message=>severity-success
                                              v1       = lines( lt_raw_rows )
                                              v2       = ls_file-filename ) )
                 TO reported-salesorder.

        CATCH cx_root.
          " typical cause: file not saved by Excel or not an .xlsx
          APPEND VALUE #( %cid = ls_key-%cid ) TO failed-salesorder.
          APPEND VALUE #( %cid = ls_key-%cid
                          %msg = new_message( id       = zcl_otc_so_excel_parser=>gc_msgid
                                              number   = '012'
                                              severity = if_abap_behv_message=>severity-error ) )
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
  METHOD finalize.          ENDMETHOD.
  METHOD check_before_save. ENDMETHOD.
  METHOD save.              ENDMETHOD.   " part 3: start the background process here
  METHOD cleanup.           ENDMETHOD.
  METHOD cleanup_finalize.  ENDMETHOD.
ENDCLASS.
