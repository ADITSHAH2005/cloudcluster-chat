#!/bin/bash
# ============================================================
#  CloudCluster Chat — AWS Deploy Script
#  Runs in ~3 minutes on a free tier account.
#  Tested on: macOS, Linux, Windows Git Bash / WSL
#
#  What this creates (all FREE TIER eligible):
#   - 2 DynamoDB tables  (connections + messages)
#   - 4 Lambda functions (connect, disconnect, sendMessage, getHistory)
#   - 1 API Gateway WebSocket API
#   - 1 API Gateway REST API (for history)
#   - IAM Role for Lambda execution
# ============================================================
set -e

# ── Config (edit these) ──────────────────────────────────────
APP_NAME="cloudcluster-chat"
REGION="${AWS_REGION:-ap-south-1}"          # Mumbai — closest to India
STAGE="prod"

# ── Colors ───────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET} $1"; }
success() { echo -e "${GREEN}[OK]${RESET}  $1"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET} $1"; }
error()   { echo -e "${RED}[ERROR]${RESET} $1"; exit 1; }
step()    { echo -e "\n${BOLD}━━ $1 ━━${RESET}"; }

# ── Pre-flight checks ─────────────────────────────────────────
step "Pre-flight checks"
command -v aws  >/dev/null 2>&1 || error "AWS CLI not found. Install: https://aws.amazon.com/cli/"
command -v zip  >/dev/null 2>&1 || error "zip not found. Install with: sudo apt install zip"
command -v python3 >/dev/null 2>&1 || error "python3 not found."

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) \
  || error "AWS credentials not configured. Run: aws configure"
success "AWS account: $ACCOUNT_ID  region: $REGION"

LAMBDA_ROLE_NAME="${APP_NAME}-lambda-role"
CONNECTIONS_TABLE="${APP_NAME}-connections"
MESSAGES_TABLE="${APP_NAME}-messages"

# ── Step 1: IAM Role ─────────────────────────────────────────
step "1/7  IAM Role"
TRUST='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}'

ROLE_ARN=$(aws iam get-role --role-name "$LAMBDA_ROLE_NAME" \
  --query Role.Arn --output text 2>/dev/null || true)

if [ -z "$ROLE_ARN" ]; then
  ROLE_ARN=$(aws iam create-role \
    --role-name "$LAMBDA_ROLE_NAME" \
    --assume-role-policy-document "$TRUST" \
    --query Role.Arn --output text)
  
  aws iam attach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess

  aws iam attach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn arn:aws:iam::aws:policy/AmazonAPIGatewayInvokeFullAccess

  aws iam attach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

  info "Waiting 10s for IAM role propagation..."
  sleep 10
fi
success "Role ARN: $ROLE_ARN"

# ── Step 2: DynamoDB Tables ───────────────────────────────────
step "2/7  DynamoDB Tables"

create_table_if_missing() {
  local NAME=$1; local KEY_SCHEMA=$2; local ATTR_DEFS=$3; local EXTRA=$4
  if ! aws dynamodb describe-table --table-name "$NAME" --region "$REGION" >/dev/null 2>&1; then
    aws dynamodb create-table \
      --table-name "$NAME" \
      --attribute-definitions $ATTR_DEFS \
      --key-schema $KEY_SCHEMA \
      --billing-mode PAY_PER_REQUEST \
      --region "$REGION" $EXTRA >/dev/null
    aws dynamodb wait table-exists --table-name "$NAME" --region "$REGION"
    success "Created table: $NAME"
  else
    success "Table exists: $NAME"
  fi
}

# Connections table
create_table_if_missing "$CONNECTIONS_TABLE" \
  "AttributeName=connectionId,KeyType=HASH" \
  "AttributeName=connectionId,AttributeType=S"

# Messages table with GSI for room+timestamp queries
create_table_if_missing "$MESSAGES_TABLE" \
  "AttributeName=messageId,KeyType=HASH" \
  "AttributeName=messageId,AttributeType=S AttributeName=room,AttributeType=S AttributeName=timestamp,AttributeType=S" \
  "--global-secondary-indexes '[{\"IndexName\":\"room-timestamp-index\",\"KeySchema\":[{\"AttributeName\":\"room\",\"KeyType\":\"HASH\"},{\"AttributeName\":\"timestamp\",\"KeyType\":\"RANGE\"}],\"Projection\":{\"ProjectionType\":\"ALL\"}}]'"

# Enable TTL on both tables
aws dynamodb update-time-to-live \
  --table-name "$CONNECTIONS_TABLE" \
  --time-to-live-specification "Enabled=true,AttributeName=ttl" \
  --region "$REGION" >/dev/null 2>&1 || true

aws dynamodb update-time-to-live \
  --table-name "$MESSAGES_TABLE" \
  --time-to-live-specification "Enabled=true,AttributeName=ttl" \
  --region "$REGION" >/dev/null 2>&1 || true

# ── Step 3: Package Lambda functions ─────────────────────────
step "3/7  Package Lambda functions"
BACKEND_DIR="$(dirname "$0")/../backend"
DIST_DIR="/tmp/${APP_NAME}-dist"
mkdir -p "$DIST_DIR"

package_lambda() {
  local NAME=$1; local FILE=$2
  zip -j "$DIST_DIR/${NAME}.zip" "$BACKEND_DIR/${FILE}" >/dev/null
  success "Packaged: $NAME"
}

package_lambda "connect"     "connect.py"
package_lambda "disconnect"  "disconnect.py"
package_lambda "sendmessage" "send_message.py"
package_lambda "gethistory"  "get_history.py"

# ── Step 4: Create/Update Lambda functions ────────────────────
step "4/7  Lambda Functions"

PLACEHOLDER_ENV="Variables={CONNECTIONS_TABLE=${CONNECTIONS_TABLE},MESSAGES_TABLE=${MESSAGES_TABLE},APIGW_ENDPOINT=placeholder}"

create_or_update_lambda() {
  local NAME=$1; local HANDLER=$2; local ZIP=$3
  local FN_NAME="${APP_NAME}-${NAME}"
  
  if aws lambda get-function --function-name "$FN_NAME" --region "$REGION" >/dev/null 2>&1; then
    aws lambda update-function-code \
      --function-name "$FN_NAME" \
      --zip-file "fileb://$DIST_DIR/${ZIP}.zip" \
      --region "$REGION" >/dev/null
    success "Updated: $FN_NAME"
  else
    aws lambda create-function \
      --function-name  "$FN_NAME" \
      --runtime        python3.12 \
      --role           "$ROLE_ARN" \
      --handler        "$HANDLER" \
      --zip-file       "fileb://$DIST_DIR/${ZIP}.zip" \
      --timeout        30 \
      --memory-size    256 \
      --environment    "$PLACEHOLDER_ENV" \
      --region         "$REGION" >/dev/null
    success "Created: $FN_NAME"
  fi
}

create_or_update_lambda "connect"     "connect.handler"      "connect"
create_or_update_lambda "disconnect"  "disconnect.handler"   "disconnect"
create_or_update_lambda "sendmessage" "send_message.handler" "sendmessage"
create_or_update_lambda "gethistory"  "get_history.handler"  "gethistory"

# ── Step 5: WebSocket API Gateway ─────────────────────────────
step "5/7  WebSocket API Gateway"

WS_API_ID=$(aws apigatewayv2 get-apis --region "$REGION" \
  --query "Items[?Name=='${APP_NAME}-ws'].ApiId" --output text 2>/dev/null)

if [ -z "$WS_API_ID" ] || [ "$WS_API_ID" == "None" ]; then
  WS_API_ID=$(aws apigatewayv2 create-api \
    --name "${APP_NAME}-ws" \
    --protocol-type WEBSOCKET \
    --route-selection-expression '$request.body.type' \
    --region "$REGION" \
    --query ApiId --output text)
  success "Created WebSocket API: $WS_API_ID"
else
  success "WebSocket API exists: $WS_API_ID"
fi

WS_ENDPOINT="https://${WS_API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"
APIGW_MGMT_ENDPOINT="${WS_ENDPOINT}"

# Helper: create integration + route
create_ws_route() {
  local ROUTE=$1; local FN_SUFFIX=$2
  local FN_NAME="${APP_NAME}-${FN_SUFFIX}"
  local FN_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${FN_NAME}"
  local INTEGRATION_URI="arn:aws:apigateway:${REGION}:lambda:path/2015-03-31/functions/${FN_ARN}/invocations"

  INTEGRATION_ID=$(aws apigatewayv2 create-integration \
    --api-id "$WS_API_ID" \
    --integration-type AWS_PROXY \
    --integration-uri "$INTEGRATION_URI" \
    --region "$REGION" \
    --query IntegrationId --output text)

  aws apigatewayv2 create-route \
    --api-id "$WS_API_ID" \
    --route-key "$ROUTE" \
    --target "integrations/${INTEGRATION_ID}" \
    --region "$REGION" >/dev/null

  # Grant API Gateway permission to invoke Lambda
  aws lambda add-permission \
    --function-name "$FN_NAME" \
    --statement-id  "apigw-ws-${ROUTE//\$/}-$(date +%s)" \
    --action        lambda:InvokeFunction \
    --principal     apigateway.amazonaws.com \
    --source-arn    "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${WS_API_ID}/*/${ROUTE}" \
    --region "$REGION" >/dev/null 2>&1 || true

  success "Route $ROUTE → $FN_NAME"
}

create_ws_route "\$connect"    "connect"
create_ws_route "\$disconnect" "disconnect"
create_ws_route "message"      "sendmessage"

# Deploy WebSocket stage
aws apigatewayv2 create-stage \
  --api-id "$WS_API_ID" \
  --stage-name "$STAGE" \
  --auto-deploy \
  --region "$REGION" >/dev/null 2>&1 || \
aws apigatewayv2 update-stage \
  --api-id "$WS_API_ID" \
  --stage-name "$STAGE" \
  --auto-deploy \
  --region "$REGION" >/dev/null 2>&1 || true

# ── Step 6: REST API for history ──────────────────────────────
step "6/7  REST API (message history)"

REST_API_ID=$(aws apigateway get-rest-apis --region "$REGION" \
  --query "items[?name=='${APP_NAME}-rest'].id" --output text 2>/dev/null)

if [ -z "$REST_API_ID" ] || [ "$REST_API_ID" == "None" ]; then
  REST_API_ID=$(aws apigateway create-rest-api \
    --name "${APP_NAME}-rest" \
    --region "$REGION" \
    --query id --output text)
fi

ROOT_ID=$(aws apigateway get-resources --rest-api-id "$REST_API_ID" \
  --region "$REGION" --query 'items[?path==`/`].id' --output text)

HISTORY_RESOURCE_ID=$(aws apigateway get-resources --rest-api-id "$REST_API_ID" \
  --region "$REGION" --query 'items[?path==`/history`].id' --output text 2>/dev/null || true)

if [ -z "$HISTORY_RESOURCE_ID" ] || [ "$HISTORY_RESOURCE_ID" == "None" ]; then
  HISTORY_RESOURCE_ID=$(aws apigateway create-resource \
    --rest-api-id "$REST_API_ID" \
    --parent-id "$ROOT_ID" \
    --path-part "history" \
    --region "$REGION" \
    --query id --output text)
fi

GETHISTORY_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${APP_NAME}-gethistory"
INTEGRATION_URI="arn:aws:apigateway:${REGION}:lambda:path/2015-03-31/functions/${GETHISTORY_ARN}/invocations"

aws apigateway put-method \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$HISTORY_RESOURCE_ID" \
  --http-method GET \
  --authorization-type NONE \
  --region "$REGION" >/dev/null 2>&1 || true

aws apigateway put-integration \
  --rest-api-id "$REST_API_ID" \
  --resource-id "$HISTORY_RESOURCE_ID" \
  --http-method GET \
  --type AWS_PROXY \
  --integration-http-method POST \
  --uri "$INTEGRATION_URI" \
  --region "$REGION" >/dev/null 2>&1 || true

aws lambda add-permission \
  --function-name "${APP_NAME}-gethistory" \
  --statement-id  "apigw-rest-get-$(date +%s)" \
  --action        lambda:InvokeFunction \
  --principal     apigateway.amazonaws.com \
  --source-arn    "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${REST_API_ID}/*/GET/history" \
  --region "$REGION" >/dev/null 2>&1 || true

aws apigateway create-deployment \
  --rest-api-id "$REST_API_ID" \
  --stage-name "$STAGE" \
  --region "$REGION" >/dev/null

REST_ENDPOINT="https://${REST_API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"
success "REST endpoint: $REST_ENDPOINT/history"

# ── Step 7: Update Lambda env vars with real endpoints ────────
step "7/7  Wiring endpoints into Lambda env vars"

REAL_ENV="Variables={CONNECTIONS_TABLE=${CONNECTIONS_TABLE},MESSAGES_TABLE=${MESSAGES_TABLE},APIGW_ENDPOINT=${APIGW_MGMT_ENDPOINT}}"

for FN in connect disconnect sendmessage; do
  aws lambda update-function-configuration \
    --function-name "${APP_NAME}-${FN}" \
    --environment "$REAL_ENV" \
    --region "$REGION" >/dev/null
done

# gethistory only needs the tables
aws lambda update-function-configuration \
  --function-name "${APP_NAME}-gethistory" \
  --environment "Variables={CONNECTIONS_TABLE=${CONNECTIONS_TABLE},MESSAGES_TABLE=${MESSAGES_TABLE}}" \
  --region "$REGION" >/dev/null

success "All Lambda functions updated"

# ── Done — print config ───────────────────────────────────────
WS_URL="wss://${WS_API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════════════╗${RESET}"
echo -e "${GREEN}║        DEPLOYMENT COMPLETE  ✓                     ║${RESET}"
echo -e "${GREEN}╚═══════════════════════════════════════════════════╝${RESET}"
echo ""
echo -e "${BOLD}WebSocket URL (paste into frontend/.env):${RESET}"
echo -e "  ${CYAN}REACT_APP_WS_URL=${WS_URL}${RESET}"
echo ""
echo -e "${BOLD}REST API URL:${RESET}"
echo -e "  ${CYAN}REACT_APP_API_URL=${REST_ENDPOINT}${RESET}"
echo ""
echo -e "${BOLD}DynamoDB Tables:${RESET}"
echo -e "  ${CYAN}${CONNECTIONS_TABLE}${RESET}"
echo -e "  ${CYAN}${MESSAGES_TABLE}${RESET}"
echo ""
echo -e "Copy the two REACT_APP_ lines above into ${BOLD}frontend/.env${RESET}"
echo -e "Then run: ${BOLD}cd frontend && npm install && npm start${RESET}"
echo ""

# Save to .env file automatically
cat > "$(dirname "$0")/../frontend/.env" << EOF
REACT_APP_WS_URL=${WS_URL}
REACT_APP_API_URL=${REST_ENDPOINT}
EOF
success ".env written to frontend/.env automatically!"
