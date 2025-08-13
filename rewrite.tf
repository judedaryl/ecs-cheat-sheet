
data "archive_file" "path_rewrite_lambda" {
  type        = "zip"
  output_path = "lambdas/archives/lambda_zip_path_rewrite.zip"
  source {
    content  = <<EOF
'use strict';

export const handler = (event, context, callback) => {
  var request = event.Records[0].cf.request;
  var appName = 'sample_app-ui'
  var revision = 'latest'
  var uri = request.uri;
  const modifyAppHeaders = (start) => {
    var parts = uri.split('/')
    var app = parts[start];
    var actualUri = parts.slice(start + 1)
    request.uri = '/' + actualUri.join('/')
    request.headers["x-sample_app-forwarded-app"] = [
      { "key": "x-sample_app-forwarded-app", "value": app }
    ];
    request.headers["x-sample_app-app-type"] = [
      { "key": "x-sample_app-app-type", "value": "api" }
    ];
  }
  if (uri.startsWith("api")) {
    modifyAppHeaders(1)
  } else if (uri.startsWith("/api")) {
    modifyAppHeaders(2)
  } else if (uri.includes('.')) {
    var parts = uri.split('/').filter(q => q != '')
    var actualUri = [appName, revision].concat(parts)
    request.uri = '/' + actualUri.join('/')
  } else {
    request.uri = `/$${appName}/$${revision}/index.html`;
  }
  callback(null, request)
};
EOF
    filename = "main.mjs"
  }
}

resource "aws_lambda_function" "path_rewrite_lambda" {
  provider         = aws.aws_hub
  function_name    = "rewrite_path"
  role             = aws_iam_role.iam_for_lambda.arn
  publish          = false
  source_code_hash = base64sha256(data.archive_file.path_rewrite_lambda.output_path)
  filename         = data.archive_file.path_rewrite_lambda.output_path

  handler = "main.handler"
  runtime = "nodejs18.x"
  timeout = 30

  tags = local.global_tags
  tracing_config {
    mode = "PassThrough"
  }
  ephemeral_storage {
    size = 512
  }
  layers        = []
  architectures = ["x86_64"]
  depends_on = [
    data.archive_file.path_rewrite_lambda
  ]
}