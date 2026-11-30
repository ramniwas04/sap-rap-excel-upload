@EndUserText.label: 'Excel file for sales order upload'
define abstract entity ZD_OTC_SO_UPLOAD_FILE
{
  @Semantics.largeObject: { mimeType: 'MimeType',
                            fileName: 'FileName',
                            contentDispositionPreference: #ATTACHMENT,
                            acceptableMimeTypes: [ 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ] }
  @EndUserText.label: 'Excel file (.xlsx)'
  Attachment : abap.rawstring(0);

  @Semantics.mimeType: true
  @UI.hidden: true
  MimeType   : abap.char(128);

  @UI.hidden: true
  FileName   : abap.char(128);

  _Param     : association to parent ZD_OTC_SO_UPLOAD_PARAM;
}
