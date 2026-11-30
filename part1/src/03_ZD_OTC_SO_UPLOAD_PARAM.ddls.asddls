@EndUserText.label: 'Parameter: sales order Excel upload'
define root abstract entity ZD_OTC_SO_UPLOAD_PARAM
{
  // shown in the dialog; becomes the title of the application log in part 3
  @EndUserText.label: 'Upload description (optional)'
  UploadNote : abap.char(40);

  // deep parameter: the file travels as its own (child) entity → Edm.Stream in a ComplexType
  _File      : composition [1] of ZD_OTC_SO_UPLOAD_FILE;
}
