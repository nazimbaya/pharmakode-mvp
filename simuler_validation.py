import io
import sys
from fpdf import FPDF
from fpdf.enums import XPos, YPos
import qrcode


def generer_bilan_demo(nom_patient, telephone, ref_dossier):
    url_portail = f"https://resultats.labo-elamel.dz/consulter?d={ref_dossier}&pin=4829"
    qr_img = qrcode.make(url_portail)
    buf = io.BytesIO()
    qr_img.save(buf, format="PNG")
    buf.seek(0)

    pdf = FPDF()
    pdf.add_page()
    pdf.set_font("Helvetica", "B", 14)
    pdf.cell(0, 10, "LABORATOIRE D'ANALYSES MEDICALES EL-AMEL", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.set_font("Helvetica", "", 11)
    pdf.cell(0, 8, "Biologie Medicale - Hematologie - Biochimie - Hormonologie", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.ln(5)
    pdf.cell(0, 8, f"Dossier : {ref_dossier}", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.cell(0, 8, f"Patient : {nom_patient}", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.cell(0, 8, f"Mobile  : {telephone}", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.ln(5)
    pdf.cell(0, 8, "RESULTATS VALIDES :", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.cell(0, 7, "- Glycemie a jeun : 0.94 g/L   [0.70 - 1.10]", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.cell(0, 7, "- HbA1c           : 5.4 %      [4.0 - 6.0]", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.cell(0, 7, "- TSH us          : 2.15 mUI/L [0.27 - 4.20]", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.ln(6)
    pdf.cell(0, 8, "Scannez le QR code ci-dessous pour consulter l'original :", new_x=XPos.LMARGIN, new_y=YPos.NEXT)
    pdf.image(buf, x=15, y=pdf.get_y() + 4, w=40)

    chemin = f"./Exports_SIL/Bilan_{ref_dossier}.pdf"
    pdf.output(chemin)
    print(f"PDF généré : {chemin}")


if __name__ == "__main__":
    tel_cible = sys.argv[1] if len(sys.argv) > 1 else "0793933911"
    ref = sys.argv[2] if len(sys.argv) > 2 else "2026-101"
    generer_bilan_demo("Karim Benali", tel_cible, ref)