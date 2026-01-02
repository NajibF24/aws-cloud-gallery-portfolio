# ☁️ AWS Cloud Gallery (IaC Terraform & Docker)

![AWS](https://img.shields.io/badge/AWS-ap--southeast--3-orange?style=flat-square&logo=amazon-aws)
![Terraform](https://img.shields.io/badge/Infrastructure-Terraform-purple?style=flat-square&logo=terraform)
![Docker](https://img.shields.io/badge/App-Docker-blue?style=flat-square&logo=docker)
![Python](https://img.shields.io/badge/Backend-Flask-yellow?style=flat-square&logo=python)
![Status](https://img.shields.io/badge/Status-Portfolio_Ready-green?style=flat-square)

**AWS Cloud Gallery** adalah aplikasi manajemen dokumen sederhana yang dibangun di atas infrastruktur **AWS Region Jakarta (`ap-southeast-3`)**. Project ini mendemonstrasikan implementasi **Infrastructure as Code (IaC)** menggunakan Terraform untuk membangun jaringan (VPC), server (EC2), database (RDS), dan storage (S3) secara otomatis.

Aplikasi ini mensimulasikan skenario *Real-World* di mana user mengupload gambar/dokumen, file fisik disimpan secara aman di **Private S3 Bucket**, dan metadata file dicatat di **RDS MySQL**.

---

## 🏗️ Arsitektur & Desain

Project ini menggunakan arsitektur **3-Tier Logic** yang disederhanakan untuk efisiensi biaya namun tetap aman.

### Fitur Utama Infrastruktur:
* **VPC Custom:** Jaringan terisolasi `10.0.0.0/16` di Region Jakarta.
* **Keamanan Database:** RDS diletakkan di *Private Subnet*, tidak bisa diakses langsung dari internet (Security Best Practice).
* **IAM Roles:** Server EC2 mengakses S3 menggunakan *Instance Profile* (tanpa hardcode Access Key).
* **Security Groups:** Firewall yang membatasi port hanya untuk HTTP (Port 5000) dan SSH (Port 22).

---

## 🛠️ Teknologi

| Komponen | Teknologi | Deskripsi |
| :--- | :--- | :--- |
| **Cloud Provider** | AWS | Region Jakarta (ap-southeast-3) |
| **IaC** | Terraform | Provisioning Network, Compute, Storage, DB |
| **App Container** | Docker | Packaging aplikasi Python Flask & Dependencies |
| **Backend** | Python Flask | Logic aplikasi & AWS SDK (Boto3) |
| **Frontend** | HTML + Tailwind | UI Responsif Modern |
| **Database** | AWS RDS | Managed MySQL Database |

---

## 🚀 Panduan Instalasi (Deployment Guide)

Ikuti langkah-langkah ini untuk menjalankan project di akun AWS Anda.

### Prasyarat
* Akun AWS (Free Tier Recommended).
* **AWS CLI** terinstall dan terkonfigurasi (`aws configure`).
* **Terraform** (v1.0+) terinstall.

### Langkah 1: Provisioning Infrastruktur (Terraform)
Masuk ke direktori terraform dan jalankan perintah berikut untuk membangun infrastruktur:

    cd terraform

    # 1. Inisialisasi Terraform & Download Provider AWS
    terraform init

    # 2. Cek rencana pembuatan resource
    terraform plan

    # 3. Eksekusi pembuatan (Ketik 'yes' saat diminta)
    # Catatan: Proses ini memakan waktu 5-10 menit karena pembuatan RDS.
    terraform apply

Setelah selesai, **simpan Output** yang muncul di terminal. Anda akan membutuhkannya untuk langkah selanjutnya:
* `website_url`: (IP Public EC2 Anda)
* `rds_endpoint`: (Host Database RDS)
* `s3_bucket_name`: (Nama Bucket S3 yang dibuat)

### Langkah 2: Deploy Aplikasi ke Server
Karena project ini belum menggunakan CI/CD otomatis penuh, kita akan melakukan deploy manual ke server EC2.

1. **Copy Source Code ke Server:**
   Ganti `<IP_PUBLIC>` dengan IP dari output Terraform tadi (pastikan kunci SSH `.pem` Anda ada di folder yang benar).

       # Dari folder root project
       scp -r app/ ubuntu@<IP_PUBLIC>:/home/ubuntu/

2. **SSH ke Server:**

       ssh ubuntu@<IP_PUBLIC>

3. **Build & Run Docker (Di dalam server):**

       cd app
    
       # Build Image Docker
       sudo docker build -t cloud-gallery .
    
       # Jalankan Container
       # PENTING: Ganti nilai di bawah sesuai Output Terraform Anda!
       sudo docker run -d -p 5000:5000 \
         -e S3_BUCKET="<NAMA_BUCKET_ANDA>" \
         -e AWS_REGION="ap-southeast-3" \
         -e DB_HOST="<RDS_ENDPOINT_ANDA>" \
         -e DB_USER="admin" \
         -e DB_PASSWORD="passwordSangatRahasia123!" \
         -e DB_NAME="gallerydb" \
         --name gallery-app \
         cloud-gallery

### Langkah 3: Tes Aplikasi
Buka browser dan akses URL berikut:
`http://<IP_PUBLIC_ANDA>:5000`

Coba upload gambar. Jika sukses, gambar akan muncul di galeri grid, yang menandakan koneksi ke **S3** dan **RDS** berhasil.

---

## 📂 Struktur Project

    .
    ├── app/                  # Source Code Aplikasi
    │   ├── templates/        # Frontend HTML (Tailwind CSS)
    │   ├── app.py            # Backend Logic (Flask)
    │   ├── Dockerfile        # Container Config
    │   └── requirements.txt  # Python Dependencies
    ├── terraform/            # Infrastructure as Code
    │   ├── main.tf           # Resource AWS (EC2, S3, RDS, VPC, SG, IAM)
    │   ├── outputs.tf        # Output variables (IP, Endpoint)
    │   └── provider.tf       # Config AWS Provider
    └── README.md             # Dokumentasi Project

---

## 🧹 Cleanup (PENTING!)
Untuk menghindari tagihan AWS yang berjalan terus, **wajib** hapus resource setelah selesai demo.

    cd terraform
    terraform destroy -auto-approve

---
**Author:** Najib Fauzan
**License:** MIT