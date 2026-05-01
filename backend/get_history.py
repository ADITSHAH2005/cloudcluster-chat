"""
Lambda handler: getHistory  (REST GET, NOT WebSocket)
Returns last N messages for a room from DynamoDB.
Called by frontend on page load via HTTP GET.

URL: GET /history?room=general&limit=50
"""
import json, boto3, os
from boto3.dynamodb.conditions import Key, Attr

dynamodb     = boto3.resource("dynamodb")
messages_tbl = dynamodb.Table(os.environ["MESSAGES_TABLE"])

CORS_HEADERS = {
    "Access-Control-Allow-Origin":  "*",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Allow-Methods": "GET,OPTIONS",
    "Content-Type":                 "application/json",
}

def handler(event, context):
    # CORS preflight
    if event.get("httpMethod") == "OPTIONS":
        return {"statusCode": 200, "headers": CORS_HEADERS, "body": ""}

    params = event.get("queryStringParameters") or {}
    room   = params.get("room", "general")[:32]
    limit  = min(int(params.get("limit", 50)), 100)

    # Query DynamoDB — GSI: room-timestamp-index
    resp = messages_tbl.query(
        IndexName="room-timestamp-index",
        KeyConditionExpression=Key("room").eq(room),
        ScanIndexForward=False,   # newest first
        Limit=limit,
    )

    messages = resp.get("Items", [])
    # Reverse so oldest → newest for the UI
    messages.reverse()

    return {
        "statusCode": 200,
        "headers":    CORS_HEADERS,
        "body":       json.dumps({"room": room, "messages": messages}),
    }
