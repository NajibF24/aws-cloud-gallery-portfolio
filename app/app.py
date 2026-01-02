import os
import boto3
import pymysql
from flask import Flask, render_template, request, redirect, url_for
from datetime import datetime

app = Flask(__name__)

# --- CONFIGURATION (Diambil dari Environment Variable) ---
S3_BUCKET = os.environ.get('S3_BUCKET')
AWS_REGION = os.environ.get('AWS_REGION', 'ap-southeast-3')
DB_HOST = os.environ.get('DB_HOST')
DB_USER = os.environ.get('DB_USER')
DB_PASSWORD = os.environ.get('DB_PASSWORD')
DB_NAME = os.environ.get('DB_NAME')

# --- AWS S3 CLIENT ---
# Tidak perlu masukin Access Key disini, karena EC2 pakai IAM Role!
s3 = boto3.client('s3', region_name=AWS_REGION)

def get_db_connection():
    return pymysql.connect(
        host=DB_HOST,
        user=DB_USER,
        password=DB_PASSWORD,
        database=DB_NAME,
        cursorclass=pymysql.cursors.DictCursor
    )

def init_db():
    """Membuat tabel jika belum ada"""
    conn = get_db_connection()
    with conn.cursor() as cursor:
        cursor.execute("""
            CREATE TABLE IF NOT EXISTS uploads (
                id INT AUTO_INCREMENT PRIMARY KEY,
                filename VARCHAR(255) NOT NULL,
                s3_url TEXT NOT NULL,
                upload_time DATETIME DEFAULT CURRENT_TIMESTAMP
            )
        """)
    conn.commit()
    conn.close()

@app.route('/', methods=['GET', 'POST'])
def index():
    if request.method == 'POST':
        file = request.files['file']
        if file:
            filename = file.filename
            # 1. Upload ke S3
            s3.upload_fileobj(file, S3_BUCKET, filename, ExtraArgs={'ContentType': file.content_type})
            
            # Generate URL (Public Access or Presigned)
            # Karena ini demo, kita asumsi bucket public read atau kita construct URL
            url = f"https://{S3_BUCKET}.s3.{AWS_REGION}.amazonaws.com/{filename}"
            
            # 2. Simpan Metadata ke RDS
            conn = get_db_connection()
            with conn.cursor() as cursor:
                cursor.execute("INSERT INTO uploads (filename, s3_url) VALUES (%s, %s)", (filename, url))
            conn.commit()
            conn.close()
            
            return redirect(url_for('index'))

    # GET Request: Ambil data dari DB
    try:
        conn = get_db_connection()
        with conn.cursor() as cursor:
            cursor.execute("SELECT * FROM uploads ORDER BY upload_time DESC")
            files = cursor.fetchall()
            # Format display data
            display_files = [{'name': f['filename'], 'url': f['s3_url'], 'date': f['upload_time']} for f in files]
        conn.close()
    except Exception as e:
        print(e)
        display_files = []

    return render_template('index.html', files=display_files)

if __name__ == '__main__':
    # Init DB table on start
    try:
        init_db()
    except Exception as e:
        print(f"DB Init failed: {e}")
        
    app.run(host='0.0.0.0', port=5000)