"""
Lambda handler: sendMessage
Fires when a client sends a message over WebSocket.
Saves message to DynamoDB and broadcasts to all room members.

Message types handled:
  - "message"     : normal chat message → broadcast to room
  - "typing"      : typing indicator    → broadcast, NOT saved
  - "ping"        : keep-alive          → reply pong to sender only
"""
import json, boto3, os, uuid
from datetime import datetime, timezone
from boto3.dynamodb.conditions import Attr

dynamodb         = boto3.resource("dynamodb")
connections_tbl  = dynamodb.Table(os.environ["CONNECTIONS_TABLE"])
messages_tbl     = dynamodb.Table(os.environ["MESSAGES_TABLE"])
apigw_url        = os.environ["APIGW_ENDPOINT"]

def _apigw():
    return boto3.client("apigatewaymanagementapi", endpoint_url=apigw_url)

def _send(apigw, connection_id, payload: dict):
    """Send JSON payload to a single connection; clean up stale ones."""
    try:
        apigw.post_to_connection(
            ConnectionId=connection_id,
            Data=json.dumps(payload).encode()
        )
        return True
    except apigw.exceptions.GoneException:
        connections_tbl.delete_item(Key={"connectionId": connection_id})
        return False
    except Exception as e:
        print(f"[WARN] send failed to {connection_id}: {e}")
        return False

def _broadcast(apigw, room: str, payload: dict, exclude: str = None):
    """Send payload to all connections in a room."""
    conns = connections_tbl.scan(
        FilterExpression=Attr("room").eq(room)
    ).get("Items", [])

    sent = 0
    for conn in conns:
        cid = conn["connectionId"]
        if cid == exclude:
            continue
        if _send(apigw, cid, payload):
            sent += 1
    print(f"[BROADCAST] room=#{room} sent={sent} payload_type={payload.get('type')}")

def handler(event, context):
    connection_id = event["requestContext"]["connectionId"]
    apigw = _apigw()

    # Parse body
    try:
        body = json.loads(event.get("body") or "{}")
    except json.JSONDecodeError:
        return {"statusCode": 400, "body": "Invalid JSON"}

    msg_type = body.get("type", "message")

    # ── Ping / keep-alive ────────────────────────────────────────────────────
    if msg_type == "ping":
        _send(apigw, connection_id, {"type": "pong"})
        return {"statusCode": 200, "body": "pong"}

    # Fetch sender info
    resp = connections_tbl.get_item(Key={"connectionId": connection_id})
    sender = resp.get("Item", {})
    username = sender.get("username", "Anonymous")
    room     = sender.get("room", "general")

    # ── Typing indicator ─────────────────────────────────────────────────────
    if msg_type == "typing":
        _broadcast(apigw, room, {
            "type":     "typing",
            "username": username,
            "room":     room,
        }, exclude=connection_id)
        return {"statusCode": 200, "body": "ok"}

    # ── Normal message ────────────────────────────────────────────────────────
    content = str(body.get("content", "")).strip()[:2000]
    if not content:
        return {"statusCode": 400, "body": "Empty message"}

    message_id = str(uuid.uuid4())
    timestamp  = int(datetime.now(timezone.utc).timestamp() * 1000)

    # Persist to DynamoDB
    messages_tbl.put_item(Item={
        "messageId":  message_id,
        "room":       room,
        "username":   username,
        "content":    content,
        "timestamp":  timestamp,
        "connectionId": connection_id,
        "ttl":        int(datetime.now(timezone.utc).timestamp()) + 86400 * 7,  # 7 day TTL
    })

    # Build broadcast payload
    outbound = {
        "type":      "message",
        "messageId": message_id,
        "username":  username,
        "content":   content,
        "room":      room,
        "timestamp": timestamp,
    }

    # Broadcast to ALL room members (including sender so they get messageId)
    _broadcast(apigw, room, outbound)

    print(f"[MESSAGE] #{room} {username}: {content[:60]}")
    return {"statusCode": 200, "body": "Message sent"}
