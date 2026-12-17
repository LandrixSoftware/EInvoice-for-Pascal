<?xml version="1.0" encoding="UTF-8"?>
<!-- Test stylesheet for the output filter of LandrixEInvoiceKositVisualization:
     copies the content of /page unchanged, so a test can hand the filter any
     page through WriteHtmlFromXr, independent of the KoSIT release. -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="html" encoding="UTF-8" include-content-type="no" escape-uri-attributes="no"/>
  <xsl:param name="lang"/>
  <xsl:template match="/">
    <html><body><xsl:copy-of select="/page/node()"/></body></html>
  </xsl:template>
</xsl:stylesheet>
