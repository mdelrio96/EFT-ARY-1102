# ---------- Capa Data: Amazon RDS MySQL Multi-AZ ----------
# Primaria en una subred Data y standby sincronico en la otra AZ; ante una falla
# RDS promueve el standby y el endpoint no cambia.
#
# Dos credenciales, ambas generadas aqui y guardadas solo en el estado de
# Terraform (bucket S3 privado, cifrado y versionado):
#   - admin: usuario maestro, lo usa solo el Job de esquema
#   - app:   usuario con SELECT/INSERT/UPDATE/DELETE sobre cleanmarket.*,
#            lo usan los pods de EKS y la Lambda procesar-orden

resource "random_password" "db_admin" {
  length  = 24
  special = false
}

resource "random_password" "db_app" {
  length  = 24
  special = false
}

resource "aws_db_subnet_group" "main" {
  name        = "${local.name}-db-subnets"
  description = "Subredes privadas Data en dos AZ"
  subnet_ids  = aws_subnet.data[*].id
  tags        = { Name = "${local.name}-db-subnets", Layer = "data" }
}

resource "aws_db_instance" "main" {
  identifier     = "${local.name}-db"
  engine         = "mysql"
  engine_version = var.db_engine_version
  instance_class = var.db_instance_class

  db_name  = var.db_name
  username = var.db_admin_user
  password = random_password.db_admin.result
  port     = 3306

  # lab.md: RDS solo admite gp2, hasta 100 GB.
  allocated_storage = 20
  storage_type      = "gp2"
  storage_encrypted = true

  multi_az               = var.db_multi_az
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  backup_retention_period = var.db_backup_retention_days
  backup_window           = "06:00-06:30"
  maintenance_window      = "sun:07:00-sun:07:30"
  copy_tags_to_snapshot   = true

  auto_minor_version_upgrade = true
  apply_immediately          = true

  # Laboratorio: se destruye al terminar, sin snapshot final.
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true

  tags = { Name = "${local.name}-db", Layer = "data" }
}
