"""
Lambda handler: $connect
Fires when a WebSocket client connects.
Stores connectionId + username in DynamoDB.
"""
import json, boto3, os
from datetime import datetime, timezone

dynamodb = boto3.resource("dynamodb")
table    = dynamodb.Table(os.environ["CONNECTIONS_TABLE"])

def handler(event, context):
    connection_id = event["requestContext"]["connectionId"]
    query_params  = event.get("queryStringParameters") or {}
    username      = query_params.get("username", "Anonymous")[:32]
    room          = query_params.get("room", "general")[:32]

    # Store connection
    table.put_item(Item={
        "connectionId": connection_id,
        "username":     username,
        "room":         room,
        "connectedAt":  datetime.now(timezone.utc).isoformat(),
        "ttl":          int(datetime.now(timezone.utc).timestamp()) + 7200,  # 2hr TTL
    })

    print(f"[CONNECT] {username} joined #{room} ({connection_id})")
    return {"statusCode": 200, "body": "Connected"}
