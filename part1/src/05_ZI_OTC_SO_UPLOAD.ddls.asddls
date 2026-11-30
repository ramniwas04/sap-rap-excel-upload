@AccessControl.authorizationCheck: #NOT_REQUIRED   // part 3: DCL inheriting from I_SalesOrder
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
      CreatedByUser
}
// marker set by the upload: Customer Purchase Order Type XLSU (no Z table needed)
where CustomerPurchaseOrderType = 'XLSU'
