variable "application" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "tags" {
  type = map(string)
}

variable "image" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "cpu" {
  type = number
}

variable "memory" {
  type = number
}

variable "role_arn" {
  type = string
}

variable "scale_count" {
  type = number
}

variable "exposed_port" {
  type = number
}

variable "container_environment_variables" {
  type = any
}

data "aws_ecr_repository" "repository" {
  name = var.image
}

data "aws_region" "current" {}

data "aws_ecs_cluster" "main" {
  cluster_name = format("sample_app-ecs-cluster-%s", var.environment)
}

data "aws_security_group" "all" {
  name = format("sample_app-sg-all-%s", var.environment)
}

data "aws_iam_role" "ecs_execution_role" {
  name = format("sample_app-ecs-exec-role-%s", var.environment)

}

locals {
  resource_name  = "${var.application}-%s-${var.environment}"
  container_port = var.exposed_port
}

data "aws_lb" "main" {
  name = format("sample_app-alb-%s", var.environment)
}

data "aws_lb_listener" "http" {
  load_balancer_arn = data.aws_lb.main.arn
  port              = 80
}

resource "aws_lb_target_group" "app" {
  name        = format(local.resource_name, "alb-tg")
  port        = var.exposed_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    path                = "/healthz"
    healthy_threshold   = 2
    unhealthy_threshold = 10
  }

  tags = merge(var.tags, {
    Name = format(local.resource_name, "alb-tg")
  })
}

resource "aws_lb_listener_rule" "http_listener_rule" {
  listener_arn = data.aws_lb_listener.http.arn
  priority     = 1

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  condition {
    http_header {
      http_header_name = "x-sample_app-forwarded-app"
      values           = [var.application]
    }
  }
  tags = merge(var.tags, {
    Name = format(local.resource_name, "http-listener")
  })
  depends_on = [aws_lb_target_group.app]
}

# CloudWatch Log Group
resource "aws_cloudwatch_log_group" "log_group" {
  name              = format("/ecs/%s", var.application)
  retention_in_days = 30

  tags = {
    Environment = var.environment
    Application = var.application
  }
}

resource "aws_ecs_task_definition" "task" {
  family                   = format(local.resource_name, "task")
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  task_role_arn            = var.role_arn
  execution_role_arn       = data.aws_iam_role.ecs_execution_role.arn

  container_definitions = jsonencode([
    {
      name  = "app"
      image = format("%s:%s", data.aws_ecr_repository.repository.repository_url, var.image_tag)

      environment = tolist([for key, value in var.container_environment_variables : {
        name  = key,
        value = value
      }])

      portMappings = [
        {
          containerPort = var.exposed_port
          hostPort      = var.exposed_port
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = format("/ecs/%s", var.application)
          "awslogs-region"        = data.aws_region.current.name
          "awslogs-stream-prefix" = "ecs"
        }
      }
    }
  ])

  tags = merge(var.tags, {
    Name = format(local.resource_name, "task")
  })

  depends_on = [aws_cloudwatch_log_group.log_group]
}


resource "aws_ecs_service" "service" {
  name            = format(local.resource_name, "svc")
  cluster         = data.aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.task.arn
  desired_count   = var.scale_count
  launch_type     = "FARGATE"
  network_configuration {
    security_groups  = [data.aws_security_group.all.id]
    subnets          = var.subnet_ids
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = 4000
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  deployment_controller {
    type = "ECS"
  }


  tags = merge(var.tags, {
    Name = format(local.resource_name, "ecs-svc")
  })

  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [
    aws_lb_target_group.app,
    aws_lb_listener_rule.http_listener_rule
  ]
}
