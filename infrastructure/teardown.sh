#!/bin/bash
# CloudCluster Chat — Teardown Script
# Deletes ALL AWS resources created by deploy.sh
# Run when you're done with the demo to avoid any charges.

set -e
APP_NAME="cloudcluster-chat"
REGION="${AWS_REGION:-ap-south-1}"

RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; RESET='\033[0m'
info()    { echo -e "${CYAN}[DEL]${RESET}  $1"; }
success() { echo -e "${GREEN}[OK]${RESET}   $1"; }

echo -e "${RED}This will delete all CloudCluster Chat AWS resources.${RESET}"
read -p "Are you sure? (yes/no): " CONFIRM
[ "$CONFIRM" != "yes" ] && echo "Aborted." && exit 0

# Lambda functions
for FN in connect disconnect sendmessage gethistory; do
  aws lambda delete-function --function-name "${APP_NAME}-${FN}" --region "$REGION" 2>/dev/null && \
    success "Deleted Lambda: ${APP_NAME}-${FN}" || info "Not found: ${APP_NAME}-${FN}"
done

# DynamoDB tables
for TBL in "${APP_NAME}-connections" "${APP_NAME}-messages"; do
  aws dynamodb delete-table --table-name "$TBL" --region "$REGION" 2>/dev/null && \
    success "Deleted table: $TBL" || info "Not found: $TBL"
done

# WebSocket API
WS_API_ID=$(aws apigatewayv2 get-apis --region "$REGION" \
  --query "Items[?Name=='${APP_NAME}-ws'].ApiId" --output text 2>/dev/null)
[ -n "$WS_API_ID" ] && [ "$WS_API_ID" != "None" ] && \
  aws apigatewayv2 delete-api --api-id "$WS_API_ID" --region "$REGION" && \
  success "Deleted WebSocket API: $WS_API_ID"

# REST API
REST_API_ID=$(aws apigateway get-rest-apis --region "$REGION" \
  --query "items[?name=='${APP_NAME}-rest'].id" --output text 2>/dev/null)
[ -n "$REST_API_ID" ] && [ "$REST_API_ID" != "None" ] && \
  aws apigateway delete-rest-api --rest-api-id "$REST_API_ID" --region "$REGION" && \
  success "Deleted REST API: $REST_API_ID"

# IAM Role
aws iam detach-role-policy --role-name "${APP_NAME}-lambda-role" \
  --policy-arn arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess 2>/dev/null || true
aws iam detach-role-policy --role-name "${APP_NAME}-lambda-role" \
  --policy-arn arn:aws:iam::aws:policy/AmazonAPIGatewayInvokeFullAccess 2>/dev/null || true
aws iam detach-role-policy --role-name "${APP_NAME}-lambda-role" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole 2>/dev/null || true
aws iam delete-role --role-name "${APP_NAME}-lambda-role" 2>/dev/null && \
  success "Deleted IAM role" || true

echo ""
echo -e "${GREEN}All resources deleted. Your AWS account is clean.${RESET}"
