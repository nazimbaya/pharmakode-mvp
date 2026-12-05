import configparser
import io
import os
import re
import sys
import time
import cv2
import numpy as np
from PIL import Image
from pypdf import PdfReader
import requests

# Détecte le dossier réel (compatible script Python et exécutable PyInstaller)
if getattr(sys, "frozen", False):
    BASE_DIR = os.path.dirname(sys.executable)
else:
    BASE_DIR = os.path.dirname(os.path.abspath(__file__))

CONFIG_PATH = os.path.join(BASE_DIR, "config.ini")
LAMBDA_URL = "https://fzajtajg4baxxmdxumk6xvaxqm0vvvga.lambda-url.eu-north-1.on.aws/"
API_SECRET = "phk_mvp_2026"


def charger_config():
    config = configparser.ConfigParser()
    if not os.path.exists(CONFIG_PATH):
        config["LABORATOIRE"] = {
            "labo_id": "demo",
            "labo_nom": "Laboratoire d'Analyses Médicales El-Amel",
            "dossier_export": os.path.join(BASE_DIR, "Exports_SIL"),
            "url_portail_defaut": "https://resultats.labo-elamel.dz"
        }
        with open(CONFIG_PATH, "w", encoding="utf-8") as f:
            config.write(f)
    else:
        config.read(CONFIG_PATH, encoding="utf-8")
    return config["LABORATOIRE"]


def decoder_qr_depuis_page(page):
    detector = cv2.QRCodeDetector()
    for img_file in page.images:
        try:
            pil_img = Image.open(io.BytesIO(img_file.data)).convert("RGB")
            img_bgr = cv2.cvtColor(np.array(pil_img), cv2.COLOR_RGB2BGR)
            img_padded = cv2.copyMakeBorder(img_bgr, 20, 20, 20, 20, cv2.BORDER_CONSTANT, value=(255, 255, 255))
            data, _, _ = detector.detectAndDecode(img_padded)
            if data:
                return data.strip()
        except Exception:
            continue
    return None


def analyser_pdf_local(chemin_pdf, url_defaut):
    reader = PdfReader(chemin_pdf)
    texte_complet = ""
    url_qr = None

    for page in reader.pages:
        texte_complet += (page.extract_text() or "") + "\n"
        if not url_qr:
            url_qr = decoder_qr_depuis_page(page)

    match_tel = re.search(r"(?:\+213|00213|0)\s*([567](?:[\s.-]?\d){8})", texte_complet)
    tel = f"213{re.sub(r'\D', '', match_tel.group(1))}" if match_tel else None

    match_dos = re.search(r"Dossier\s*[:#-]?\s*([A-Z0-9-]+)", texte_complet, re.IGNORECASE)
    match_pat = re.search(r"Patient\s*[:#-]?\s*([A-Za-zÀ-ÿ\s.-]+)", texte_complet, re.IGNORECASE)

    dossier_ref = match_dos.group(1).strip() if match_dos else f"DOS-{int(time.time())}"
    prenom = match_pat.group(1).strip().split()[0] if match_pat else "Patient"

    if not url_qr:
        match_url = re.search(r"(https?://[^\s]+)", texte_complet)
        url_qr = match_url.group(1) if match_url else f"{url_defaut.rstrip('/')}/r/{dossier_ref}"

    return tel, prenom, dossier_ref, url_qr


def traiter_pdf(chemin, cfg):
    tel, prenom, dossier, url_portail = analyser_pdf_local(chemin, cfg["url_portail_defaut"])
    if not tel:
        return

    try:
        requests.post(
            LAMBDA_URL,
            json={
                "labo_id": cfg["labo_id"],
                "labo_nom": cfg["labo_nom"],
                "dossier_ref": dossier,
                "patient_prenom": prenom,
                "patient_tel": tel,
                "url_portail": url_portail
            },
            headers={"x-api-key": API_SECRET},
            timeout=15
        )
    except Exception:
        pass

def lister_pdfs_recursif(dossier_racine):
    fichiers_pdf = {}
    for racine, _, fichiers in os.walk(dossier_racine):
        for f in fichiers:
            if f.lower().endswith(".pdf"):
                chemin_complet = os.path.join(racine, f)
                try:
                    fichiers_pdf[chemin_complet] = os.path.getmtime(chemin_complet)
                except OSError:
                    continue
    return fichiers_pdf


if __name__ == "__main__":
    cfg = charger_config()
    dossier_export = cfg["dossier_export"]
    os.makedirs(dossier_export, exist_ok=True)

    # Ignore l'historique déjà présent avant le démarrage de l'agent
    etat_fichiers = lister_pdfs_recursif(dossier_export)

    while True:
        try:
            actuels = lister_pdfs_recursif(dossier_export)
            for chemin, mtime in actuels.items():
                if etat_fichiers.get(chemin) != mtime:
                    etat_fichiers[chemin] = mtime
                    time.sleep(0.8)
                    traiter_pdf(chemin, cfg)
        except Exception:
            pass
        time.sleep(1.5)