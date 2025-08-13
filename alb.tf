resource "aws_lb" "main" {
  name               = format(local.resource_name, "alb")
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.public_subnets.subnet_ids

  enable_deletion_protection = false

  tags = merge(local.global_tags, {
    Name = format(local.resource_name, "alb")
  })
}


resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "application/json"
      message_body = jsonencode({
        "healthy" = true
      })
      status_code = "200"
    }
  }
}


resource "aws_security_group" "alb" {
  name        = format(local.resource_name, "alb-sg")
  description = "Security group for ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.global_tags, {
    Name = format(local.resource_name, "alb-sg")
  })
}


resource "aws_cloudfront_distribution" "sample_app" {
  origin {
    connection_attempts      = 3
    connection_timeout       = 10
    domain_name              = aws_s3_bucket.static_uis.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.static_uis.id
    origin_id                = aws_s3_bucket.static_uis.bucket_regional_domain_name
  }

  origin {
    connection_attempts = 3
    connection_timeout  = 10
    domain_name         = aws_lb.main.dns_name
    origin_id           = "alb-origin"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  enabled         = true
  is_ipv6_enabled = true

  aliases = [var.sample_app_fqdn]

  ordered_cache_behavior {
    path_pattern     = "/api/*"
    allowed_methods  = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "alb-origin"
    compress         = true

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 0
    max_ttl                = 0

    forwarded_values {
      query_string = true
      headers      = ["*"]

      cookies {
        forward = "all"
      }
    }

    lambda_function_association {
      event_type   = "origin-request"
      lambda_arn   = "${aws_lambda_function.path_rewrite_lambda.arn}:${aws_lambda_function.path_rewrite_lambda.version}"
      include_body = false
    }
  }

  default_cache_behavior {
    cache_policy_id  = data.aws_cloudfront_cache_policy.managed_caching_optimized.id
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = aws_s3_bucket.static_uis.bucket_regional_domain_name
    compress         = true

    viewer_protocol_policy = "allow-all"
    min_ttl                = 0
    default_ttl            = 0 #3600
    max_ttl                = 0 #86400

    lambda_function_association {
      event_type   = "origin-request"
      lambda_arn   = "${aws_lambda_function.path_rewrite_lambda.arn}:${aws_lambda_function.path_rewrite_lambda.version}"
      include_body = false
    }

  }

  price_class = "PriceClass_All"
  web_acl_id  = var.waf_web_acl

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  tags = merge({ "Name" = "sample_app_ui_distribution" }, local.global_tags)

  viewer_certificate {
    acm_certificate_arn            = aws_acm_certificate.sample_app.arn
    minimum_protocol_version       = "TLSv1.2_2021"
    ssl_support_method             = "sni-only"
    cloudfront_default_certificate = true
  }

  lifecycle {
    ignore_changes = [
      viewer_certificate[0].cloudfront_default_certificate
    ]
  }

  depends_on = [
    aws_lambda_function.path_rewrite_lambda
  ]
}