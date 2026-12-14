@AccessControl.authorizationCheck: #CHECK          // DCL ZC_OTC_SO_UPLOAD (file 08)
@Metadata.allowExtensions: true
@EndUserText.label: 'Sales Order Upload Monitor'
define root view entity ZC_OTC_SO_UPLOAD
  provider contract transactional_query
  as projection on ZI_OTC_SO_UPLOAD
{
      // click on the order number → Manage Sales Orders / VA03 (all "SalesOrder" apps of the user's launchpad)
      @Consumption.semanticObject: 'SalesOrder'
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
      CreatedByUser,
      OverallSDProcessStatus,
      OverallDeliveryStatus,
      OverallOrdReltdBillgStatus
}
