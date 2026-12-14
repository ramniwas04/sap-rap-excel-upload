@AccessControl.authorizationCheck: #CHECK          // DCL ZI_OTC_SO_UPLOAD (file 06)
@EndUserText.label: 'Sales orders created by Excel upload'
define root view entity ZI_OTC_SO_UPLOAD
  as select from I_SalesOrder
{
  key SalesOrder,
      SalesOrderType,
      SalesOrganization,
      DistributionChannel,
      OrganizationDivision,
      SoldToParty,
      PurchaseOrderByCustomer,
      CustomerPurchaseOrderType,
      @Semantics.amount.currencyCode: 'TransactionCurrency'
      TotalNetAmount,
      TransactionCurrency,
      CreationDate,
      CreatedByUser,

      // status columns (if a name differs on your release: Ctrl+Space inside I_SalesOrder)
      OverallSDProcessStatus,
      OverallDeliveryStatus,
      OverallOrdReltdBillgStatus
}
// marker set by the upload: Customer Purchase Order Type XLSU (no Z table needed)
where CustomerPurchaseOrderType = 'XLSU'
