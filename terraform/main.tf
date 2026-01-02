terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "ap-southeast-3" # Jakarta Region
}

# --- TAMBAHKAN INI DI BAGIAN ATAS (Di bawah provider "aws") ---
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # ID Resmi Canonical (Pembuat Ubuntu)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# --- 1. NETWORKING (VPC) ---
resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "Portfolio-VPC" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "Portfolio-IGW" }
}

# Public Subnet (Untuk EC2 App)
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = "ap-southeast-3a"
  tags = { Name = "Public-Subnet-App" }
}

# Private Subnet 1 (Untuk RDS - Wajib ada 2 AZ untuk RDS)
resource "aws_subnet" "private_1" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "ap-southeast-3a"
  tags = { Name = "Private-Subnet-RDS-1" }
}

# Private Subnet 2 (Untuk RDS - Wajib ada 2 AZ untuk RDS)
resource "aws_subnet" "private_2" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.3.0/24"
  availability_zone = "ap-southeast-3b"
  tags = { Name = "Private-Subnet-RDS-2" }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}

resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public_rt.id
}

# --- 2. SECURITY GROUPS ---
resource "aws_security_group" "web_sg" {
  name        = "web-server-sg"
  description = "Allow HTTP and SSH"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 80
    to_port     = 5000 # Port Flask App
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # Warning: Di production, batasi ke IP kamu saja
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "db_sg" {
  name        = "rds-db-sg"
  description = "Allow MySQL from Web Server only"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.web_sg.id] # Hanya menerima dari EC2
  }
}

# --- 3. STORAGE (S3) ---
# Generate nama unik karena nama bucket global
resource "random_id" "bucket_id" {
  byte_length = 4
}

resource "aws_s3_bucket" "gallery_bucket" {
  bucket = "jkt-portfolio-gallery-${random_id.bucket_id.hex}"
  force_destroy = true # Biar bisa di destroy via terraform walaupun ada isinya
}

# Agar file bisa dilihat public (Untuk demo)
resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket = aws_s3_bucket.gallery_bucket.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "public_read" {
  bucket = aws_s3_bucket.gallery_bucket.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicReadGetObject"
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.gallery_bucket.arn}/*"
      },
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.public_access]
}

# --- 4. DATABASE (RDS) ---
resource "aws_db_subnet_group" "rds_subnet_group" {
  name       = "main-subnet-group"
  subnet_ids = [aws_subnet.private_1.id, aws_subnet.private_2.id]
}

resource "aws_db_instance" "default" {
  allocated_storage      = 10
  db_name                = "gallerydb"
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t3.micro" # Free tier eligible
  username               = "admin"
  password               = "passwordSangatRahasia123!" # Di production gunakan Secrets Manager!
  parameter_group_name   = "default.mysql8.0"
  skip_final_snapshot    = true
  vpc_security_group_ids = [aws_security_group.db_sg.id]
  db_subnet_group_name   = aws_db_subnet_group.rds_subnet_group.name
  publicly_accessible    = false
}

# --- 5. IAM ROLE (Agar EC2 bisa akses S3 tanpa Access Key manual) ---
resource "aws_iam_role" "ec2_s3_role" {
  name = "ec2_s3_access_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "s3_full_access" {
  role       = aws_iam_role.ec2_s3_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "ec2_s3_profile"
  role = aws_iam_role.ec2_s3_role.name
}

# --- 6. COMPUTE (EC2) ---
resource "aws_instance" "web_app" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  key_name      = "kunci-portofolio"
  subnet_id     = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web_sg.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name
  # User Data: Script yang jalan saat server nyala pertama kali
  # Kita install Docker dan langsung jalankan App nya
  user_data = <<-EOF
              #!/bin/bash
              apt-get update
              apt-get install -y docker.io python3-pip git
              
              # Pull Project (Karena ini simulasi, kita buat file manual di server via echo)
              # Di dunia nyata, kita akan 'git clone' dari repo github kamu
              
              mkdir -p /home/ubuntu/app
              cd /home/ubuntu/app
              
              # Buat struktur file simpel (Ini simulasi copy file)
              # Di production, step ini diganti 'git clone https://github.com/user/repo.git'
              
              # Jalankan Container dengan Environment Variables dari Terraform
              docker run -d -p 5000:5000 \
                -e S3_BUCKET=${aws_s3_bucket.gallery_bucket.id} \
                -e AWS_REGION=ap-southeast-3 \
                -e DB_HOST=${aws_db_instance.default.address} \
                -e DB_USER=${aws_db_instance.default.username} \
                -e DB_PASSWORD=${aws_db_instance.default.password} \
                -e DB_NAME=${aws_db_instance.default.db_name} \
                --name gallery-app \
                python:3.9-slim sh -c "pip install flask boto3 pymysql cryptography && python -c 'print(\"App Started Placeholder\")'"
              
              # Note: Karena kode app ada di lokal kamu, 
              # Cara paling mudah deploy manual untuk pemula tanpa CI/CD kompleks:
              # 1. SSH ke server ini
              # 2. Upload folder 'app' kamu
              # 3. docker build -t myapp .
              # 4. docker run (dengan env vars di atas)
              EOF

  tags = {
    Name = "Web-Server-Gallery"
  }
}

# --- OUTPUTS ---
output "website_url" {
  value = "http://${aws_instance.web_app.public_ip}:5000"
}

output "rds_endpoint" {
  value = aws_db_instance.default.address
}

output "s3_bucket_name" {
  value = aws_s3_bucket.gallery_bucket.id
}