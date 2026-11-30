"! Console test: create ONE sales order via the released BO I_SalesOrderTP.
"! Run in ADT with F9 (ABAP Console). ABAP language version: ABAP for Cloud Development.
"! Goal: prove field names, mandatory fields, authorization, PO type XLSU and numbering
"! BEFORE building the app.
CLASS zcl_otc_so_eml_test DEFINITION
  PUBLIC FINAL CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.
    " Values proven in this system (VA01 + console test, 22 Nov 2026).
    " Internal format = WITH leading zeros (conversion exits are not called in ABAP Cloud).
    CONSTANTS:
      gc_order_type TYPE c LENGTH 4  VALUE 'TA',      " internal code! 'OR' is only the display (conversion exit AUART)
      gc_sales_org  TYPE c LENGTH 4  VALUE 'US10',
      gc_distr_chan TYPE c LENGTH 2  VALUE '10',
      gc_division   TYPE c LENGTH 2  VALUE '10',
      gc_sold_to    TYPE c LENGTH 10 VALUE '5000002002',
      gc_material   TYPE c LENGTH 40 VALUE 'BOREHEAD',
      gc_quantity   TYPE p LENGTH 13 DECIMALS 3 VALUE '2',
      gc_po_type    TYPE c LENGTH 4  VALUE 'XLSU'.    " marker: created by Excel upload (T176)
ENDCLASS.


CLASS zcl_otc_so_eml_test IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.

    DATA(lv_delivery_date) = cl_abap_context_info=>get_system_date( ) + 7.
    DATA(lv_customer_po)   = |EML-TEST-{ cl_abap_context_info=>get_system_time( ) }|.

    " 1) Create header + 1 item in the transactional buffer of I_SalesOrderTP
    MODIFY ENTITIES OF i_salesordertp
      ENTITY salesorder
        CREATE FIELDS ( salesordertype salesorganization distributionchannel
                        organizationdivision soldtoparty purchaseorderbycustomer
                        customerpurchaseordertype requesteddeliverydate )
        WITH VALUE #( ( %cid                      = 'H1'
                        salesordertype            = gc_order_type
                        salesorganization         = gc_sales_org
                        distributionchannel       = gc_distr_chan
                        organizationdivision      = gc_division
                        soldtoparty               = gc_sold_to
                        purchaseorderbycustomer   = lv_customer_po
                        customerpurchaseordertype = gc_po_type
                        requesteddeliverydate     = lv_delivery_date ) )
        CREATE BY \_item
        FIELDS ( product requestedquantity )
        WITH VALUE #( ( %cid_ref = 'H1'
                        %target  = VALUE #( ( %cid              = 'I1'
                                              product           = gc_material
                                              requestedquantity = gc_quantity ) ) ) )
      MAPPED   DATA(ls_mapped)
      FAILED   DATA(ls_failed)
      REPORTED DATA(ls_reported).

    " 2) Interaction-phase errors (these become our row-level errors later)
    IF ls_failed IS NOT INITIAL.
      out->write( '*** MODIFY failed – messages: ***' ).
      LOOP AT ls_reported-salesorder INTO DATA(ls_rep_head) WHERE %msg IS BOUND.
        out->write( |Header: { ls_rep_head-%msg->if_message~get_text( ) }| ).
      ENDLOOP.
      LOOP AT ls_reported-salesorderitem INTO DATA(ls_rep_item) WHERE %msg IS BOUND.
        out->write( |Item:   { ls_rep_item-%msg->if_message~get_text( ) }| ).
      ENDLOOP.
      ROLLBACK ENTITIES.
      RETURN.
    ENDIF.

    " 3) Save. In the console test we commit ourselves.
    "    In the RAP action we will NOT commit – the framework (or bgPF) does it.
    COMMIT ENTITIES BEGIN
      RESPONSE OF i_salesordertp
        FAILED   DATA(ls_failed_commit)
        REPORTED DATA(ls_reported_commit).

    IF ls_failed_commit IS NOT INITIAL.
      out->write( '*** COMMIT failed – messages: ***' ).
      LOOP AT ls_reported_commit-salesorder INTO DATA(ls_rep_commit) WHERE %msg IS BOUND.
        out->write( ls_rep_commit-%msg->if_message~get_text( ) ).
      ENDLOOP.
    ELSE.
      " 4) Late numbering: convert the preliminary key (%pid) into the real order number
      LOOP AT ls_mapped-salesorder INTO DATA(ls_map).
        CONVERT KEY OF i_salesordertp FROM ls_map-%pid TO DATA(ls_final_key).
        out->write( |Created sales order { ls_final_key-salesorder ALPHA = OUT } (PO { lv_customer_po }) – check in VA03: PO type XLSU| ).
      ENDLOOP.
    ENDIF.

    COMMIT ENTITIES END.

  ENDMETHOD.

ENDCLASS.
