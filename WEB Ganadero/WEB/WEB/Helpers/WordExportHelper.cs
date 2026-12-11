using System.IO.Compression;
using System.Text;
using System.Xml.Linq;

namespace WEB.Helpers
{
    /// <summary>
    /// Generador nativo de documentos Microsoft Word (.docx / Office Open XML) sin dependencias externas.
    /// Produce archivos institucionales con paleta mate (Azul Pizarra #294E70 + Verde Salvia #3C7359),
    /// encabezados de tabla repetibles por página, columnas numéricas alineadas a la derecha y bloque de firmas.
    /// </summary>
    public sealed class WordDocumentBuilder
    {
        private static readonly XNamespace W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main";
        private static readonly XNamespace Rel = "http://schemas.openxmlformats.org/package/2006/relationships";
        private static readonly XNamespace Ct = "http://schemas.openxmlformats.org/package/2006/content-types";
        private static readonly XNamespace Cp = "http://schemas.openxmlformats.org/package/2006/metadata/core-properties";
        private static readonly XNamespace Dc = "http://purl.org/dc/elements/1.1/";
        private static readonly XNamespace Dcterms = "http://purl.org/dc/terms/";
        private static readonly XNamespace Xsi = "http://www.w3.org/2001/XMLSchema-instance";

        public const string ContentType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";

        private readonly string _title;
        private readonly bool _landscape;
        private readonly List<XElement> _bodyElements = new();

        public WordDocumentBuilder(string title, bool landscape = false)
        {
            _title = title;
            _landscape = landscape;
        }

        private int PrintableWidthDxa => _landscape ? 14400 : 10800; // Letter con márgenes 0.7" (1008 dxa)

        public WordDocumentBuilder AddInstitutionalBanner(string title, string subtitle, string rightMetaLine1, string rightMetaLine2)
        {
            var leftW = (int)(PrintableWidthDxa * 0.68);
            var rightW = PrintableWidthDxa - leftW;

            var tbl = new XElement(W + "tbl",
                new XElement(W + "tblPr",
                    new XElement(W + "tblW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                    new XElement(W + "tblBorders",
                        BorderEl("top", "none", 0, "auto"),
                        BorderEl("left", "none", 0, "auto"),
                        BorderEl("bottom", "single", 18, "3C7359"),
                        BorderEl("right", "none", 0, "auto"),
                        BorderEl("insideH", "none", 0, "auto"),
                        BorderEl("insideV", "none", 0, "auto")
                    ),
                    CellMargins(160, 200, 160, 200)
                ),
                new XElement(W + "tblGrid",
                    new XElement(W + "gridCol", new XAttribute(W + "w", leftW)),
                    new XElement(W + "gridCol", new XAttribute(W + "w", rightW))
                ),
                new XElement(W + "tr",
                    new XElement(W + "tc",
                        new XElement(W + "tcPr",
                            new XElement(W + "tcW", new XAttribute(W + "w", leftW), new XAttribute(W + "type", "dxa")),
                            Shading("294E70"),
                            new XElement(W + "vAlign", new XAttribute(W + "val", "center"))
                        ),
                        Paragraph("GANADERÍA NIC · INTELIGENCIA ZOOTÉCNICA", 16, true, "C3DFD0", spaceAfter: 40),
                        Paragraph(title, 30, true, "FFFFFF", spaceAfter: 40),
                        Paragraph(subtitle, 18, false, "DCE9F5", spaceAfter: 0)
                    ),
                    new XElement(W + "tc",
                        new XElement(W + "tcPr",
                            new XElement(W + "tcW", new XAttribute(W + "w", rightW), new XAttribute(W + "type", "dxa")),
                            Shading("294E70"),
                            new XElement(W + "vAlign", new XAttribute(W + "val", "center"))
                        ),
                        Paragraph(rightMetaLine1, 18, true, "FFFFFF", align: "right", spaceAfter: 40),
                        Paragraph(rightMetaLine2, 16, false, "DCE9F5", align: "right", spaceAfter: 0)
                    )
                )
            );

            _bodyElements.Add(tbl);
            _bodyElements.Add(Paragraph("", 8, false, "1E2D3B", spaceAfter: 80));
            return this;
        }

        public WordDocumentBuilder AddInfoNote(string text, string bgHex = "EEF4F9", string borderHex = "294E70")
        {
            var tbl = new XElement(W + "tbl",
                new XElement(W + "tblPr",
                    new XElement(W + "tblW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                    new XElement(W + "tblBorders",
                        BorderEl("top", "single", 4, "DFE6ED"),
                        BorderEl("left", "single", 24, borderHex),
                        BorderEl("bottom", "single", 4, "DFE6ED"),
                        BorderEl("right", "single", 4, "DFE6ED")
                    ),
                    CellMargins(90, 140, 90, 140)
                ),
                new XElement(W + "tblGrid", new XElement(W + "gridCol", new XAttribute(W + "w", PrintableWidthDxa))),
                new XElement(W + "tr",
                    new XElement(W + "tc",
                        new XElement(W + "tcPr",
                            new XElement(W + "tcW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                            Shading(bgHex)
                        ),
                        Paragraph(text, 18, false, "1E2D3B", spaceAfter: 0)
                    )
                )
            );
            _bodyElements.Add(tbl);
            _bodyElements.Add(Paragraph("", 6, false, "1E2D3B", spaceAfter: 80));
            return this;
        }

        public WordDocumentBuilder AddKpiStrip(IReadOnlyList<(string Label, string Value, string Detail)> kpis)
        {
            if (kpis.Count == 0) return this;
            int colW = PrintableWidthDxa / kpis.Count;

            var cells = kpis.Select(k => new XElement(W + "tc",
                new XElement(W + "tcPr",
                    new XElement(W + "tcW", new XAttribute(W + "w", colW), new XAttribute(W + "type", "dxa")),
                    new XElement(W + "tcBorders",
                        BorderEl("top", "single", 12, "3C7359"),
                        BorderEl("left", "single", 4, "DFE6ED"),
                        BorderEl("bottom", "single", 4, "DFE6ED"),
                        BorderEl("right", "single", 4, "DFE6ED")
                    ),
                    Shading("F5F7F9")
                ),
                Paragraph(k.Label.ToUpperInvariant(), 15, true, "516375", spaceAfter: 30),
                Paragraph(k.Value, 26, true, "1B3249", spaceAfter: 20),
                Paragraph(k.Detail, 15, false, "3C7359", spaceAfter: 0)
            ));

            var tbl = new XElement(W + "tbl",
                new XElement(W + "tblPr",
                    new XElement(W + "tblW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                    CellMargins(90, 110, 90, 110)
                ),
                new XElement(W + "tblGrid", kpis.Select(_ => new XElement(W + "gridCol", new XAttribute(W + "w", colW)))),
                new XElement(W + "tr",
                    new XElement(W + "trPr", new XElement(W + "cantSplit")),
                    cells
                )
            );

            _bodyElements.Add(tbl);
            _bodyElements.Add(Paragraph("", 8, false, "1E2D3B", spaceAfter: 100));
            return this;
        }

        public WordDocumentBuilder AddSectionTitle(string heading, string? subtitle = null)
        {
            var pPr = new XElement(W + "pPr",
                new XElement(W + "keepNext"),
                new XElement(W + "pBdr", BorderEl("bottom", "single", 10, "3C7359")),
                new XElement(W + "spacing", new XAttribute(W + "before", "160"), new XAttribute(W + "after", subtitle == null ? "80" : "30"))
            );

            _bodyElements.Add(new XElement(W + "p",
                pPr,
                Run(heading, 22, true, "294E70")
            ));

            if (!string.IsNullOrWhiteSpace(subtitle))
            {
                _bodyElements.Add(Paragraph(subtitle, 17, false, "516375", spaceAfter: 80, keepNext: true));
            }
            return this;
        }

        public WordDocumentBuilder AddTable(
            IReadOnlyList<string> headers,
            IReadOnlyList<IReadOnlyList<string>> rows,
            IReadOnlyList<bool>? rightAlignCols = null,
            IReadOnlyList<double>? colWeightRatios = null,
            IReadOnlyList<string>? totalRow = null,
            string emptyMessage = "Sin registros disponibles.")
        {
            int colCount = headers.Count;
            if (colCount == 0) return this;

            int[] widths = new int[colCount];
            if (colWeightRatios != null && colWeightRatios.Count == colCount)
            {
                double sum = colWeightRatios.Sum();
                if (sum <= 0) sum = colCount;
                int used = 0;
                for (int i = 0; i < colCount; i++)
                {
                    widths[i] = i == colCount - 1
                        ? PrintableWidthDxa - used
                        : (int)Math.Round(PrintableWidthDxa * (colWeightRatios[i] / sum));
                    used += widths[i];
                }
            }
            else
            {
                int w = PrintableWidthDxa / colCount;
                for (int i = 0; i < colCount; i++) widths[i] = w;
            }

            var tblRows = new List<XElement>();

            // Fila de encabezados repetible en cada página
            var headerCells = new List<XElement>();
            for (int c = 0; c < colCount; c++)
            {
                string align = (rightAlignCols != null && c < rightAlignCols.Count && rightAlignCols[c]) ? "right" : "left";
                headerCells.Add(new XElement(W + "tc",
                    new XElement(W + "tcPr",
                        new XElement(W + "tcW", new XAttribute(W + "w", widths[c]), new XAttribute(W + "type", "dxa")),
                        Shading("294E70"),
                        new XElement(W + "vAlign", new XAttribute(W + "val", "center"))
                    ),
                    Paragraph(headers[c], 16, true, "FFFFFF", align: align, spaceAfter: 0)
                ));
            }
            tblRows.Add(new XElement(W + "tr",
                new XElement(W + "trPr",
                    new XElement(W + "tblHeader"),
                    new XElement(W + "cantSplit")
                ),
                headerCells
            ));

            if (rows.Count == 0)
            {
                tblRows.Add(new XElement(W + "tr",
                    new XElement(W + "tc",
                        new XElement(W + "tcPr",
                            new XElement(W + "tcW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                            new XElement(W + "gridSpan", new XAttribute(W + "val", colCount)),
                            Shading("FFFFFF")
                        ),
                        Paragraph(emptyMessage, 17, false, "516375", align: "center", spaceAfter: 0)
                    )
                ));
            }
            else
            {
                for (int r = 0; r < rows.Count; r++)
                {
                    var rowData = rows[r];
                    string bg = (r % 2 == 1) ? "F5F7F9" : "FFFFFF";
                    var cells = new List<XElement>();
                    for (int c = 0; c < colCount; c++)
                    {
                        string val = c < rowData.Count ? (rowData[c] ?? "") : "";
                        string align = (rightAlignCols != null && c < rightAlignCols.Count && rightAlignCols[c]) ? "right" : "left";
                        bool boldFirst = c == 0;
                        cells.Add(new XElement(W + "tc",
                            new XElement(W + "tcPr",
                                new XElement(W + "tcW", new XAttribute(W + "w", widths[c]), new XAttribute(W + "type", "dxa")),
                                Shading(bg),
                                new XElement(W + "vAlign", new XAttribute(W + "val", "center"))
                            ),
                            Paragraph(val, 16, boldFirst, boldFirst ? "1B3249" : "1E2D3B", align: align, spaceAfter: 0)
                        ));
                    }
                    tblRows.Add(new XElement(W + "tr",
                        new XElement(W + "trPr", new XElement(W + "cantSplit")),
                        cells
                    ));
                }
            }

            if (totalRow != null && totalRow.Count == colCount)
            {
                var totCells = new List<XElement>();
                for (int c = 0; c < colCount; c++)
                {
                    string align = (rightAlignCols != null && c < rightAlignCols.Count && rightAlignCols[c]) ? "right" : "left";
                    totCells.Add(new XElement(W + "tc",
                        new XElement(W + "tcPr",
                            new XElement(W + "tcW", new XAttribute(W + "w", widths[c]), new XAttribute(W + "type", "dxa")),
                            new XElement(W + "tcBorders", BorderEl("top", "single", 12, "294E70")),
                            Shading("EEF4F9"),
                            new XElement(W + "vAlign", new XAttribute(W + "val", "center"))
                        ),
                        Paragraph(totalRow[c] ?? "", 16, true, "1B3249", align: align, spaceAfter: 0)
                    ));
                }
                tblRows.Add(new XElement(W + "tr",
                    new XElement(W + "trPr", new XElement(W + "cantSplit")),
                    totCells
                ));
            }

            var tbl = new XElement(W + "tbl",
                new XElement(W + "tblPr",
                    new XElement(W + "tblW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                    new XElement(W + "tblBorders",
                        BorderEl("top", "single", 6, "294E70"),
                        BorderEl("left", "single", 4, "DFE6ED"),
                        BorderEl("bottom", "single", 8, "294E70"),
                        BorderEl("right", "single", 4, "DFE6ED"),
                        BorderEl("insideH", "single", 4, "E6EDF3"),
                        BorderEl("insideV", "single", 4, "E6EDF3")
                    ),
                    CellMargins(70, 95, 70, 95)
                ),
                new XElement(W + "tblGrid", widths.Select(w => new XElement(W + "gridCol", new XAttribute(W + "w", w)))),
                tblRows
            );

            _bodyElements.Add(tbl);
            _bodyElements.Add(Paragraph("", 6, false, "1E2D3B", spaceAfter: 90));
            return this;
        }

        public WordDocumentBuilder AddSignatureBlock(string leftTitle, string leftRole, string rightTitle, string rightRole)
        {
            int half = PrintableWidthDxa / 2;
            var tbl = new XElement(W + "tbl",
                new XElement(W + "tblPr",
                    new XElement(W + "tblW", new XAttribute(W + "w", PrintableWidthDxa), new XAttribute(W + "type", "dxa")),
                    new XElement(W + "tblBorders",
                        BorderEl("top", "none", 0, "auto"),
                        BorderEl("left", "none", 0, "auto"),
                        BorderEl("bottom", "none", 0, "auto"),
                        BorderEl("right", "none", 0, "auto"),
                        BorderEl("insideH", "none", 0, "auto"),
                        BorderEl("insideV", "none", 0, "auto")
                    ),
                    CellMargins(180, 180, 80, 180)
                ),
                new XElement(W + "tblGrid",
                    new XElement(W + "gridCol", new XAttribute(W + "w", half)),
                    new XElement(W + "gridCol", new XAttribute(W + "w", PrintableWidthDxa - half))
                ),
                new XElement(W + "tr",
                    new XElement(W + "trPr", new XElement(W + "cantSplit")),
                    new XElement(W + "tc",
                        new XElement(W + "tcPr", new XElement(W + "tcW", new XAttribute(W + "w", half), new XAttribute(W + "type", "dxa"))),
                        Paragraph("________________________________________", 16, false, "516375", align: "center", spaceAfter: 30),
                        Paragraph(leftTitle, 18, true, "1B3249", align: "center", spaceAfter: 20),
                        Paragraph(leftRole, 16, false, "516375", align: "center", spaceAfter: 0)
                    ),
                    new XElement(W + "tc",
                        new XElement(W + "tcPr", new XElement(W + "tcW", new XAttribute(W + "w", PrintableWidthDxa - half), new XAttribute(W + "type", "dxa"))),
                        Paragraph("________________________________________", 16, false, "516375", align: "center", spaceAfter: 30),
                        Paragraph(rightTitle, 18, true, "1B3249", align: "center", spaceAfter: 20),
                        Paragraph(rightRole, 16, false, "516375", align: "center", spaceAfter: 0)
                    )
                )
            );
            _bodyElements.Add(tbl);
            return this;
        }

        public byte[] Build()
        {
            using var ms = new MemoryStream();
            using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
            {
                WriteXmlEntry(zip, "[Content_Types].xml", BuildContentTypes());
                WriteXmlEntry(zip, "_rels/.rels", BuildRootRels());
                WriteXmlEntry(zip, "docProps/core.xml", BuildCoreProps());
                WriteXmlEntry(zip, "word/_rels/document.xml.rels", BuildDocumentRels());
                WriteXmlEntry(zip, "word/styles.xml", BuildStyles());
                WriteXmlEntry(zip, "word/document.xml", BuildDocument());
            }
            return ms.ToArray();
        }

        private XDocument BuildDocument()
        {
            var pgSz = _landscape
                ? new XElement(W + "pgSz", new XAttribute(W + "w", "15840"), new XAttribute(W + "h", "12240"), new XAttribute(W + "orient", "landscape"))
                : new XElement(W + "pgSz", new XAttribute(W + "w", "12240"), new XAttribute(W + "h", "15840"));

            var sectPr = new XElement(W + "sectPr",
                pgSz,
                new XElement(W + "pgMar",
                    new XAttribute(W + "top", "720"),
                    new XAttribute(W + "right", "720"),
                    new XAttribute(W + "bottom", "720"),
                    new XAttribute(W + "left", "720"),
                    new XAttribute(W + "header", "450"),
                    new XAttribute(W + "footer", "450"),
                    new XAttribute(W + "gutter", "0")
                )
            );

            var body = new XElement(W + "body", _bodyElements);
            body.Add(sectPr);

            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(W + "document",
                    new XAttribute(XNamespace.Xmlns + "w", W.NamespaceName),
                    body
                )
            );
        }

        private static XDocument BuildStyles()
        {
            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(W + "styles",
                    new XAttribute(XNamespace.Xmlns + "w", W.NamespaceName),
                    new XElement(W + "docDefaults",
                        new XElement(W + "rPrDefault",
                            new XElement(W + "rPr",
                                new XElement(W + "rFonts",
                                    new XAttribute(W + "ascii", "Segoe UI"),
                                    new XAttribute(W + "hAnsi", "Segoe UI"),
                                    new XAttribute(W + "cs", "Segoe UI")
                                ),
                                new XElement(W + "color", new XAttribute(W + "val", "1E2D3B")),
                                new XElement(W + "sz", new XAttribute(W + "val", "18")),
                                new XElement(W + "szCs", new XAttribute(W + "val", "18"))
                            )
                        )
                    )
                )
            );
        }

        private XDocument BuildCoreProps()
        {
            var iso = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ");
            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(Cp + "coreProperties",
                    new XAttribute(XNamespace.Xmlns + "cp", Cp.NamespaceName),
                    new XAttribute(XNamespace.Xmlns + "dc", Dc.NamespaceName),
                    new XAttribute(XNamespace.Xmlns + "dcterms", Dcterms.NamespaceName),
                    new XAttribute(XNamespace.Xmlns + "xsi", Xsi.NamespaceName),
                    new XElement(Dc + "title", SanitizeXml(_title)),
                    new XElement(Dc + "creator", "Ganadería NIC (.NET 9)"),
                    new XElement(Dcterms + "created", new XAttribute(Xsi + "type", "dcterms:W3CDTF"), iso),
                    new XElement(Dcterms + "modified", new XAttribute(Xsi + "type", "dcterms:W3CDTF"), iso)
                )
            );
        }

        private static XDocument BuildContentTypes()
        {
            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(Ct + "Types",
                    new XElement(Ct + "Default", new XAttribute("Extension", "rels"), new XAttribute("ContentType", "application/vnd.openxmlformats-package.relationships+xml")),
                    new XElement(Ct + "Default", new XAttribute("Extension", "xml"), new XAttribute("ContentType", "application/xml")),
                    new XElement(Ct + "Override", new XAttribute("PartName", "/word/document.xml"), new XAttribute("ContentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml")),
                    new XElement(Ct + "Override", new XAttribute("PartName", "/word/styles.xml"), new XAttribute("ContentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml")),
                    new XElement(Ct + "Override", new XAttribute("PartName", "/docProps/core.xml"), new XAttribute("ContentType", "application/vnd.openxmlformats-package.core-properties+xml"))
                )
            );
        }

        private static XDocument BuildRootRels()
        {
            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(Rel + "Relationships",
                    new XElement(Rel + "Relationship",
                        new XAttribute("Id", "rId1"),
                        new XAttribute("Type", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"),
                        new XAttribute("Target", "word/document.xml")),
                    new XElement(Rel + "Relationship",
                        new XAttribute("Id", "rId2"),
                        new XAttribute("Type", "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"),
                        new XAttribute("Target", "docProps/core.xml"))
                )
            );
        }

        private static XDocument BuildDocumentRels()
        {
            return new XDocument(
                new XDeclaration("1.0", "UTF-8", "yes"),
                new XElement(Rel + "Relationships",
                    new XElement(Rel + "Relationship",
                        new XAttribute("Id", "rId1"),
                        new XAttribute("Type", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"),
                        new XAttribute("Target", "styles.xml"))
                )
            );
        }

        private static XElement Paragraph(string text, int halfPts, bool bold, string colorHex, string align = "left", int spaceAfter = 60, bool keepNext = false)
        {
            var pPr = new XElement(W + "pPr");
            if (keepNext) pPr.Add(new XElement(W + "keepNext"));
            pPr.Add(new XElement(W + "spacing", new XAttribute(W + "before", "0"), new XAttribute(W + "after", spaceAfter.ToString())));
            pPr.Add(new XElement(W + "jc", new XAttribute(W + "val", align)));

            return new XElement(W + "p", pPr, Run(text, halfPts, bold, colorHex));
        }

        private static XElement Run(string text, int halfPts, bool bold, string colorHex)
        {
            var rPr = new XElement(W + "rPr",
                new XElement(W + "rFonts",
                    new XAttribute(W + "ascii", "Segoe UI"),
                    new XAttribute(W + "hAnsi", "Segoe UI"),
                    new XAttribute(W + "cs", "Segoe UI")
                )
            );
            if (bold) rPr.Add(new XElement(W + "b"));
            rPr.Add(new XElement(W + "color", new XAttribute(W + "val", colorHex)));
            rPr.Add(new XElement(W + "sz", new XAttribute(W + "val", halfPts.ToString())));
            rPr.Add(new XElement(W + "szCs", new XAttribute(W + "val", halfPts.ToString())));

            var clean = SanitizeXml(text);
            return new XElement(W + "r",
                rPr,
                new XElement(W + "t", new XAttribute(XNamespace.Xml + "space", "preserve"), clean)
            );
        }

        private static XElement Shading(string fillHex) =>
            new(W + "shd", new XAttribute(W + "val", "clear"), new XAttribute(W + "color", "auto"), new XAttribute(W + "fill", fillHex));

        private static XElement BorderEl(string side, string val, int sz, string color) =>
            new(W + side, new XAttribute(W + "val", val), new XAttribute(W + "sz", sz.ToString()), new XAttribute(W + "space", "0"), new XAttribute(W + "color", color));

        private static XElement CellMargins(int top, int right, int bottom, int left) =>
            new(W + "tblCellMar",
                new XElement(W + "top", new XAttribute(W + "w", top), new XAttribute(W + "type", "dxa")),
                new XElement(W + "left", new XAttribute(W + "w", left), new XAttribute(W + "type", "dxa")),
                new XElement(W + "bottom", new XAttribute(W + "w", bottom), new XAttribute(W + "type", "dxa")),
                new XElement(W + "right", new XAttribute(W + "w", right), new XAttribute(W + "type", "dxa"))
            );

        private static void WriteXmlEntry(ZipArchive zip, string entryPath, XDocument doc)
        {
            var entry = zip.CreateEntry(entryPath, CompressionLevel.Optimal);
            using var stream = entry.Open();
            using var writer = new StreamWriter(stream, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
            doc.Save(writer);
        }

        private static string SanitizeXml(string? input)
        {
            if (string.IsNullOrEmpty(input)) return string.Empty;
            var sb = new StringBuilder(input.Length);
            foreach (char ch in input)
            {
                if (ch == '\t' || ch == '\n' || ch == '\r' || (ch >= 0x20 && ch <= 0xD7FF) || (ch >= 0xE000 && ch <= 0xFFFD))
                    sb.Append(ch);
            }
            return sb.ToString();
        }
    }
}
