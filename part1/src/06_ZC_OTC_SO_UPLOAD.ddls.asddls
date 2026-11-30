@AccessControl.authorizationCheck: #NOT_REQUIRED   // part 3: DCL
@Metadata.allowExtensions: true
@EndUserText.label: 'Sales Order Upload Monitor'
define root view entity ZC_OTC_SO_UPLOAD
  provider contract transactional_query
  as projection on ZI_OTC_SO_UPLOAD
{
  key SalesOrder,
      SalesOrderType,
      SalesOrganization,
      DistributionChannel,
      OrganizationDivision,
      SoldToParty,
      PurchaseOrderByCustomer,
      CustomerPurchaseOrderType,
      TotalNetAmount,
      TransactionCurrency,
      CreationDate,
      CreatedByUser
}
