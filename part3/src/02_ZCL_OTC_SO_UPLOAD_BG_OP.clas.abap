"! bgPF operation (uncontrolled): creates the uploaded sales orders in the background.
"! One COMMIT per order → good orders are saved, a bad order is rolled back alone.
"! The object (incl. GT_ROWS) is serialized by bgPF → no Z table needed.
CLASS zcl_otc_so_upload_bg_op DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_bgmc_op_single_tx_uncontr.

    CONSTANTS gc_order_type TYPE c LENGTH 4 VALUE 'TA'.     " internal code of OR
    CONSTANTS gc_po_type    TYPE c LENGTH 4 VALUE 'XLSU'.   " marker: created by Excel upload (also used by the online duplicate info)

    METHODS constructor
      IMPORTING it_rows        TYPE zcl_otc_so_excel_parser=>tt_rows
                iv_upload_name TYPE string.

  PRIVATE SECTION.

    TYPES ty_result TYPE c LENGTH 1.          " RETURNING parameters need a complete type

    CONSTANTS: BEGIN OF gc_result,
                 created TYPE ty_result VALUE 'C',
                 skipped TYPE ty_result VALUE 'S',
                 failed  TYPE ty_result VALUE 'F',
               END OF gc_result.

    DATA gt_rows        TYPE zcl_otc_so_excel_parser=>tt_rows.
    DATA gv_upload_name TYPE string.

    "! Creates ONE order (all rows of one Order Ref) and commits it
    METHODS create_order
      IMPORTING it_items         TYPE zcl_otc_so_excel_parser=>tt_rows
                io_log           TYPE REF TO zcl_otc_so_upload_log
      RETURNING VALUE(rv_result) TYPE ty_result.
ENDCLASS.


CLASS zcl_otc_so_upload_bg_op IMPLEMENTATION.

  METHOD constructor.
    gt_rows        = it_rows.
    gv_upload_name = iv_upload_name.
  ENDMETHOD.


  METHOD if_bgmc_op_single_tx_uncontr~execute.
    DATA(lo_log) = NEW zcl_otc_so_upload_log( gv_upload_name ).
    DATA lv_created TYPE i.
    DATA lv_skipped TYPE i.
    DATA lv_failed  TYPE i.

    LOOP AT gt_rows INTO DATA(ls_row) GROUP BY ls_row-order_ref INTO DATA(lv_order_ref).
      DATA(lt_items) = VALUE zcl_otc_so_excel_parser=>tt_rows( FOR ls_item IN GROUP lv_order_ref ( ls_item ) ).

      TRY.
          DATA(lv_result) = create_order( it_items = lt_items io_log = lo_log ).
        CATCH cx_root INTO DATA(lx_error).
          " never let one order stop the whole upload
          lo_log->add_text( iv_severity = if_bali_constants=>c_severity_error
                            iv_text     = |Order { lv_order_ref }: { lx_error->get_text( ) }| ).
          lv_result = gc_result-failed.
      ENDTRY.

      CASE lv_result.
        WHEN gc_result-created. lv_created += 1.
        WHEN gc_result-skipped. lv_skipped += 1.
        WHEN OTHERS.            lv_failed  += 1.
      ENDCASE.
    ENDLOOP.

    " summary line (shown first in SLG1 / F1487 when sorted by severity)
    " Message 021: "Upload finished: &1 created, &2 skipped, &3 failed"
    lo_log->add_message( iv_severity = COND #( WHEN lv_failed > 0 THEN if_bali_constants=>c_severity_warning
                                                                  ELSE if_bali_constants=>c_severity_status )
                         iv_msgno    = '021'
                         iv_v1       = |{ lv_created }|
                         iv_v2       = |{ lv_skipped }|
                         iv_v3       = |{ lv_failed }| ).
    lo_log->save( ).
  ENDMETHOD.


  METHOD create_order.
    DATA(ls_head) = it_items[ 1 ].      " header data is equal for all rows (checked online)

    " --- 1) duplicate check: same sold-to + customer PO already uploaded? → skip (safe re-upload)
    SELECT SINGLE SalesOrder
      FROM I_SalesOrder
      WHERE SoldToParty               = @ls_head-sold_to
        AND PurchaseOrderByCustomer   = @ls_head-customer_po
        AND CustomerPurchaseOrderType = @gc_po_type
      INTO @DATA(lv_existing_order).
    IF sy-subrc = 0.
      " Message 019: "Order &1 (PO &2): skipped - already created as sales order &3"
      io_log->add_message( iv_severity = if_bali_constants=>c_severity_warning
                           iv_msgno    = '019'
                           iv_v1       = |{ ls_head-order_ref }|
                           iv_v2       = |{ ls_head-customer_po }|
                           iv_v3       = |{ lv_existing_order ALPHA = OUT }| ).
      rv_result = gc_result-skipped.
      RETURN.
    ENDIF.

    DATA(lv_delivery_date) = COND d( WHEN ls_head-delivery_date IS NOT INITIAL
                                     THEN ls_head-delivery_date
                                     ELSE cl_abap_context_info=>get_system_date( ) ).

    " --- 2) create header + all items via the released BO (same as the step 1 console test)
    MODIFY ENTITIES OF i_salesordertp
      ENTITY salesorder
        CREATE FIELDS ( salesordertype salesorganization distributionchannel
                        organizationdivision soldtoparty purchaseorderbycustomer
                        customerpurchaseordertype requesteddeliverydate )
        WITH VALUE #( ( %cid                      = 'H'
                        salesordertype            = gc_order_type
                        salesorganization         = ls_head-sales_org
                        distributionchannel       = ls_head-distr_channel
                        organizationdivision      = ls_head-division
                        soldtoparty               = ls_head-sold_to
                        purchaseorderbycustomer   = ls_head-customer_po
                        customerpurchaseordertype = gc_po_type
                        requesteddeliverydate     = lv_delivery_date ) )
        CREATE BY \_item
        FIELDS ( product requestedquantity )
        WITH VALUE #( ( %cid_ref = 'H'
                        %target  = VALUE #( FOR ls_i IN it_items INDEX INTO lv_index
                                            ( %cid              = |I{ lv_index }|
                                              product           = ls_i-material
                                              requestedquantity = ls_i-quantity ) ) ) )
      MAPPED   DATA(ls_mapped)
      FAILED   DATA(ls_failed)
      REPORTED DATA(ls_reported).

    IF ls_failed IS NOT INITIAL.
      ROLLBACK ENTITIES.
      " Message 020: "Order &1 (PO &2): not created - see the messages below"
      io_log->add_message( iv_severity = if_bali_constants=>c_severity_error
                           iv_msgno    = '020'
                           iv_v1       = |{ ls_head-order_ref }|
                           iv_v2       = |{ ls_head-customer_po }| ).
      LOOP AT ls_reported-salesorder INTO DATA(ls_rep_head) WHERE %msg IS BOUND.
        io_log->add_text( iv_severity = if_bali_constants=>c_severity_error iv_text = ls_rep_head-%msg->if_message~get_text( ) ).
      ENDLOOP.
      LOOP AT ls_reported-salesorderitem INTO DATA(ls_rep_item) WHERE %msg IS BOUND.
        io_log->add_text( iv_severity = if_bali_constants=>c_severity_error iv_text = ls_rep_item-%msg->if_message~get_text( ) ).
      ENDLOOP.
      rv_result = gc_result-failed.
      RETURN.
    ENDIF.

    " --- 3) commit THIS order (uncontrolled bgPF operation → we own the commit)
    COMMIT ENTITIES BEGIN
      RESPONSE OF i_salesordertp
        FAILED   DATA(ls_failed_commit)
        REPORTED DATA(ls_reported_commit).

    IF ls_failed_commit IS INITIAL.
      LOOP AT ls_mapped-salesorder INTO DATA(ls_map).
        CONVERT KEY OF i_salesordertp FROM ls_map-%pid TO DATA(ls_final_key).
        " Message 018: "Order &1 (PO &2): sales order &3 created"
        io_log->add_message( iv_severity = if_bali_constants=>c_severity_status
                             iv_msgno    = '018'
                             iv_v1       = |{ ls_head-order_ref }|
                             iv_v2       = |{ ls_head-customer_po }|
                             iv_v3       = |{ ls_final_key-salesorder ALPHA = OUT }| ).
      ENDLOOP.
      rv_result = gc_result-created.
    ELSE.
      " Message 020: "Order &1 (PO &2): not created - see the messages below"
      io_log->add_message( iv_severity = if_bali_constants=>c_severity_error
                           iv_msgno    = '020'
                           iv_v1       = |{ ls_head-order_ref }|
                           iv_v2       = |{ ls_head-customer_po }| ).
      LOOP AT ls_reported_commit-salesorder INTO DATA(ls_rep_commit) WHERE %msg IS BOUND.
        io_log->add_text( iv_severity = if_bali_constants=>c_severity_error iv_text = ls_rep_commit-%msg->if_message~get_text( ) ).
      ENDLOOP.
      rv_result = gc_result-failed.
    ENDIF.

    COMMIT ENTITIES END.
  ENDMETHOD.

ENDCLASS.
