"! Online pre-check of ALL upload rows (bulk selects, collects every error).
CLASS zcl_otc_so_upload_check DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    CLASS-METHODS check
      IMPORTING it_rows          TYPE zcl_otc_so_excel_parser=>tt_rows
      RETURNING VALUE(rt_errors) TYPE zcl_otc_so_excel_parser=>tt_errors.

    "! How many of the uploaded orders (sold-to + customer PO) were already created by an
    "! earlier upload? Used for an INFO message only – the background run skips them anyway.
    CLASS-METHODS count_existing_orders
      IMPORTING it_rows         TYPE zcl_otc_so_excel_parser=>tt_rows
      RETURNING VALUE(rv_count) TYPE i.

  PRIVATE SECTION.
    CLASS-METHODS check_orders
      IMPORTING it_rows   TYPE zcl_otc_so_excel_parser=>tt_rows
      CHANGING  ct_errors TYPE zcl_otc_so_excel_parser=>tt_errors.

    CLASS-METHODS check_master_data
      IMPORTING it_rows   TYPE zcl_otc_so_excel_parser=>tt_rows
      CHANGING  ct_errors TYPE zcl_otc_so_excel_parser=>tt_errors.
ENDCLASS.


CLASS zcl_otc_so_upload_check IMPLEMENTATION.

  METHOD check.
    IF it_rows IS INITIAL.
      RETURN.                      " important: FOR ALL ENTRIES with an empty table selects everything
    ENDIF.
    check_orders(      EXPORTING it_rows = it_rows CHANGING ct_errors = rt_errors ).
    check_master_data( EXPORTING it_rows = it_rows CHANGING ct_errors = rt_errors ).
    SORT rt_errors BY row_no.
  ENDMETHOD.


  METHOD check_orders.
    " a) all rows of one Order Ref must have the same header data
    LOOP AT it_rows INTO DATA(ls_row) GROUP BY ls_row-order_ref INTO DATA(lv_order_group).
      DATA(ls_first) = VALUE zcl_otc_so_excel_parser=>ty_row( ).
      LOOP AT GROUP lv_order_group INTO DATA(ls_item).
        IF ls_first IS INITIAL.
          ls_first = ls_item.
          CONTINUE.
        ENDIF.
        IF ls_item-sales_org     <> ls_first-sales_org     OR ls_item-distr_channel <> ls_first-distr_channel
        OR ls_item-division      <> ls_first-division      OR ls_item-sold_to       <> ls_first-sold_to
        OR ls_item-customer_po   <> ls_first-customer_po   OR ls_item-delivery_date <> ls_first-delivery_date.
          " Message 006: "Row &1: Order &2 header differs from row &3 (area/sold-to/PO/date)"
          APPEND VALUE #( row_no = ls_item-row_no msgno = '006'
                          v1 = ls_item-row_no v2 = ls_item-order_ref v3 = ls_first-row_no ) TO ct_errors.
        ENDIF.
      ENDLOOP.
    ENDLOOP.

    " b) one customer PO = one order (the background duplicate check relies on it)
    TYPES: BEGIN OF ty_po,
             sold_to     TYPE c LENGTH 10,
             customer_po TYPE c LENGTH 35,
             order_ref   TYPE c LENGTH 20,
             row_no      TYPE i,
           END OF ty_po.
    DATA lt_used_pos TYPE SORTED TABLE OF ty_po WITH UNIQUE KEY sold_to customer_po.

    LOOP AT it_rows INTO DATA(ls_po_row).
      READ TABLE lt_used_pos INTO DATA(ls_used) WITH TABLE KEY sold_to     = ls_po_row-sold_to
                                                               customer_po = ls_po_row-customer_po.
      IF sy-subrc <> 0.
        INSERT VALUE #( sold_to   = ls_po_row-sold_to   customer_po = ls_po_row-customer_po
                        order_ref = ls_po_row-order_ref row_no      = ls_po_row-row_no ) INTO TABLE lt_used_pos.
      ELSEIF ls_used-order_ref <> ls_po_row-order_ref.
        " Message 007: "Row &1: Customer PO &2 already used for order &3 (1 PO = 1 order)"
        APPEND VALUE #( row_no = ls_po_row-row_no msgno = '007'
                        v1 = ls_po_row-row_no v2 = ls_po_row-customer_po v3 = ls_used-order_ref ) TO ct_errors.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.


  METHOD check_master_data.
    " Bulk reads on released CDS views – one SELECT each, not one per row
    SELECT Customer, SalesOrganization, DistributionChannel, Division
      FROM I_CustomerSalesArea
      FOR ALL ENTRIES IN @it_rows
      WHERE Customer = @it_rows-sold_to
      INTO TABLE @DATA(lt_customer_areas).

    SELECT Product
      FROM I_Product
      FOR ALL ENTRIES IN @it_rows
      WHERE Product = @it_rows-material
      INTO TABLE @DATA(lt_products).

    LOOP AT it_rows INTO DATA(ls_row).
      IF NOT line_exists( lt_customer_areas[ Customer = ls_row-sold_to ] ).
        " Message 008: "Row &1: Sold-to &2 does not exist or has no sales data"
        APPEND VALUE #( row_no = ls_row-row_no msgno = '008'
                        v1 = ls_row-row_no v2 = |{ ls_row-sold_to ALPHA = OUT }| ) TO ct_errors.
      ELSEIF NOT line_exists( lt_customer_areas[ Customer            = ls_row-sold_to
                                                 SalesOrganization   = ls_row-sales_org
                                                 DistributionChannel = ls_row-distr_channel
                                                 Division            = ls_row-division ] ).
        " Message 009: "Row &1: Sold-to &2 is not set up for sales area &3"
        APPEND VALUE #( row_no = ls_row-row_no msgno = '009'
                        v1 = ls_row-row_no v2 = |{ ls_row-sold_to ALPHA = OUT }|
                        v3 = |{ ls_row-sales_org }/{ ls_row-distr_channel }/{ ls_row-division }| ) TO ct_errors.
      ENDIF.

      IF NOT line_exists( lt_products[ Product = ls_row-material ] ).
        " Message 010: "Row &1: Material &2 does not exist"
        APPEND VALUE #( row_no = ls_row-row_no msgno = '010'
                        v1 = ls_row-row_no v2 = |{ ls_row-material ALPHA = OUT }| ) TO ct_errors.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD count_existing_orders.
    TYPES: BEGIN OF ty_order_key,
             sold_to     TYPE c LENGTH 10,
             customer_po TYPE c LENGTH 35,
           END OF ty_order_key.
    DATA lt_order_keys TYPE SORTED TABLE OF ty_order_key WITH UNIQUE KEY sold_to customer_po.

    " one line per order (1 PO = 1 order was checked before)
    lt_order_keys = CORRESPONDING #( it_rows DISCARDING DUPLICATES ).
    IF lt_order_keys IS INITIAL.
      RETURN.                      " FOR ALL ENTRIES with an empty table selects everything
    ENDIF.

    " one bulk SELECT for all orders – same rule as the background duplicate check
    SELECT DISTINCT SoldToParty, PurchaseOrderByCustomer
      FROM I_SalesOrder
      FOR ALL ENTRIES IN @lt_order_keys
      WHERE SoldToParty               = @lt_order_keys-sold_to
        AND PurchaseOrderByCustomer   = @lt_order_keys-customer_po
        AND CustomerPurchaseOrderType = @zcl_otc_so_upload_bg_op=>gc_po_type
      INTO TABLE @DATA(lt_existing).

    rv_count = lines( lt_existing ).
  ENDMETHOD.

ENDCLASS.
