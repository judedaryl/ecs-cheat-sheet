locals {
  resource_name = "wzaaaup"
  global_tags = {
    wa = "wzap"
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

resource "aws_ecs_cluster" "main" {
  name = format(local.resource_name, "ecs-cluster")

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = merge({ "Name" = format(local.resource_name, "ecs-cluster") }, local.global_tags)
}

resource "aws_security_group" "ecs" {
  name        = format(local.resource_name, "ecs-sg")
  description = "Allow inbound traffic for ECS tasks"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.global_tags, {
    Name = format(local.resource_name, "ecs-svc-sg")
  })
}



## EXAMPLE TASK DEFINITION
resource "aws_ecs_task_definition" "default_task_definition" {
  family                   = format(local.resource_name, "default-task")
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.ecs_execution_role.arn
  task_role_arn            = aws_iam_role.ecs_task_role.arn

  container_definitions = jsonencode([
    {
      name  = "app"
      image = "docker.io/judedaryl/hello-world"

      portMappings = [
        {
          containerPort = 8080
          hostPort      = 8080
          protocol      = "tcp"
        }
      ]

      environment = [
        {
          name  = "AWS_REGION"
          value = var.region
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = "/ecs/app"
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "ecs"
        }
      }
    }
  ])

  tags = merge(local.global_tags, {
    Name = format(local.resource_name, "ecs-task-sg")
  })
}


# ECS Task Execution Role
resource "aws_iam_role" "ecs_execution_role" {
  name = format(local.resource_name, "ecs-exec-role")

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution_role_policy" {
  role       = aws_iam_role.ecs_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ECS Task Role (for application permissions)
resource "aws_iam_role" "ecs_task_role" {
  name = format(local.resource_name, "ecs-task-role")

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })
}

