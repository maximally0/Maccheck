"""Regenerate the offline, fillable shop checklist with ReportLab 4.4 and Liberation Fonts.
Run from the repository root. This tool is independent of the Mac app.
"""
import os
from pathlib import Path
from reportlab.graphics import renderPDF
from reportlab.graphics.barcode.qr import QrCodeWidget
from reportlab.graphics.shapes import Drawing
from reportlab.lib.colors import HexColor, white
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

font_dir = Path(os.environ.get("LIBERATION_FONTS", "/usr/share/fonts/truetype/liberation"))
for name, file in [("Helvetica", "Sans-Regular"), ("Helvetica-Bold", "Sans-Bold"), ("Times-Roman", "Serif-Regular")]:
    pdfmetrics.registerFont(TTFont("Card-" + name, str(font_dir / f"Liberation{file}.ttf")))

ROOT = Path(__file__).resolve().parents[2]
REPO = "https://github.com/maximally0/Maccheck"
GUIDE = REPO + "/blob/main/docs/first-mac.md"
W, H = A4
ink = HexColor("#112d30")
muted = HexColor("#415d60")
accent = HexColor("#05685e")
sep = HexColor("#ccdbd9")
warning = HexColor("#853617")
x0, x1 = 37, W - 37

pdf = Canvas(str(ROOT / "docs/shop-card.pdf"), pagesize=A4, pageCompression=1, invariant=True)
pdf.setTitle("MacCheck | Used MacBook inspection")
pdf.setAuthor("MacCheck contributors")
pdf.setSubject("A one-page private buyer checklist to print or fill in locally")


def text(x, top, content, size=10.4, color=ink, font="Helvetica", right=None):
    font = "Card-" + font
    width = pdf.stringWidth(content, font, size)
    if right:
        x = right - width
    if x + width > x1 + 1:
        raise ValueError(f"Text too wide ({width}): {content}")
    pdf.setFillColor(color)
    pdf.setFont(font, size)
    pdf.drawString(x, H - top, content)


def line(top):
    pdf.setStrokeColor(sep)
    pdf.setLineWidth(0.65)
    pdf.line(x0, H - top, x1, H - top)


def section(num, top, title):
    text(x0, top, num, 10, accent, "Helvetica-Bold")
    text(x0 + 29, top, title, 14.5, ink, "Helvetica-Bold")
    line(top + 8)


def check(key, top, title, detail):
    pdf.acroForm.checkbox(name=key, tooltip=title, x=x0, y=H - top - 3, size=13, borderWidth=0.75,
                          fillColor=white, textColor=accent, borderColor=accent, buttonStyle="check",
                          fieldFlags="", annotationFlags="print")
    text(x0 + 23, top, title, 10.8, ink, "Helvetica-Bold")
    text(x0 + 23, top + 13.6, detail, 10.05, muted)


def field(key, x, width, title):
    text(x, 132, title.upper(), 8.1, muted, "Helvetica-Bold")
    pdf.acroForm.textfield(name=key, tooltip=title, x=x, y=H - 158, width=width, height=21, maxlen=32 if width > 150 else 13,
                           borderWidth=0.6, borderColor=sep, textColor=ink, fillColor=white,
                           fontName="Courier", fontSize=10, annotationFlags="print")


pdf.setFillColor(accent)
pdf.rect(0, H - 5, W, 5, fill=1, stroke=0)
pdf.drawImage(str(ROOT / "Resources/AppIcon.png"), x0 - 1, H - 46, 27, 27, mask="auto")
text(x0 + 32, 37, "MacCheck", 14.8, ink, "Helvetica-Bold")
text(x0 + 117, 36, "BUYER CHECKLIST    /    01", 8.4, accent, "Helvetica-Bold")
text(x0, 80, "Buying a used MacBook", 32.5, ink, "Times-Roman")
text(x0, 100, "Ask before testing. Tick a box only after you witness the result.", 11.8, muted)
qr = QrCodeWidget(REPO, barWidth=75, barHeight=75, barLevel="M", barFillColor=ink)
drawing = Drawing(75, 75)
drawing.add(qr)
renderPDF.draw(drawing, pdf, x1 - 75, H - 90)
text(0, 100, "Get MacCheck", 9.1, accent, "Helvetica-Bold", right=x1 - 6)
pdf.linkURL(REPO, (x1 - 78, H - 104, x1, H - 12), relative=0)
field("model", x0, 207, "Model / chip / RAM / SSD")
field("ask", x0 + 219, 91, "Asking price")
field("target", x0 + 322, 88, "Target")
field("limit", x0 + 422, x1 - x0 - 422, "Walk-away limit")

section("01", 184, "Get permission and open the app")
check("safe", 212, "The Mac is safe to test and the seller agrees.",
      "Stop for swelling, liquid, unusual heat or damaged power equipment. Have the seller save their work.")
check("open", 247, "I checked the release and opened MacCheck.",
      "Finder > Downloads > MacCheck-universal.dmg > MacCheck. Verify the checksum and signing notice.")
text(x0 + 23, 276, "Use the guide if blocked. Keep Gatekeeper and SIP enabled. Never request a password.", 9.5, accent)

section("02", 306, "Compare the Mac with the listing")
check("identity", 334, "The model, chip, cores, memory and storage agree with the offer.",
      "Enter Seller details. Run Quick Scan. Check the Apple menu > About This Mac and compare the invoice.")
check("evidence", 369, "I checked battery, SSD, management and stability warnings.",
      "Open Test results. If safe and permitted, run Standard Inspection on a hard surface with power connected.")
check("physical", 404, "I tried the screen, keys, trackpad, sound, camera, wireless and every relevant port.",
      "Inspect the hinge, screws, cable and case. Ask for service records and confirm coverage privately with Apple.")

section("03", 443, "Keep your evidence before a restart or reset")
check("export", 471, "I saved the redacted ZIP to my own drive and checked that it opens.",
      "Review & export > Export ZIP. Leave identifiers and notes off. Eject the drive before unplugging it.")
check("diagnostics", 506, "I recorded Apple Diagnostics codes and any checks still missing.",
      "On Apple silicon, hold power to Options, then press Command-D. On Intel, hold D at startup.")

section("04", 545, "Witness the handover before paying")
check("authority", 573, "I verified the seller, matching serials, invoice and any organization’s release.",
      "Compare the underside, About This Mac and receipt. An employer or school must release former equipment.")
check("account", 608, "The seller removed Find My and their Apple Account, then performed the reset.",
      "Only the seller should back up and erase their Mac. Never enter your own logins on the seller’s system.")
check("setup", 643, "I watched online activation and setup through to the desktop.",
      "Use a trusted connection. Recheck Device Management. Agree on written transfer and return terms.")

pdf.setFillColor(HexColor("#fcf1e9"))
pdf.roundRect(x0, H - 739, x1 - x0, 62, 7, fill=1, stroke=0)
text(x0 + 14, 698, "Do not pay with an unresolved lock or enrollment.", 12, warning, "Helvetica-Bold")
text(x0 + 14, 714, "Stop for a prior owner’s account, Remote Management, deferred enrollment or a recovery lock.", 10, warning)
text(x0 + 14, 728, "A scan cannot prove ownership or rule out later management. A discount cannot remove a lock.", 10, warning)
text(x0, 762, "On your own device", 10.5, ink, "Helvetica-Bold")
text(x0, 777, "Review report.html. For pricing, share only reviewed report.json and ai-analysis-prompt.md with an AI you trust.", 9.9, muted)
line(795)
text(x0, 813, "github.com/maximally0/Maccheck", 9.8, accent, "Helvetica-Bold")
text(0, 813, "First-time guide    /    macOS 13+    /    1 of 1", 9.2, muted, right=x1)
pdf.linkURL(REPO, (x0, H - 817, x0 + 174, H - 801), relative=0)
pdf.linkURL(GUIDE, (x1 - 190, H - 817, x1, H - 801), relative=0)
pdf.showPage()
pdf.save()
