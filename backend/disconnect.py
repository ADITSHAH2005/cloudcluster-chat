"""
Lambda handler: $disconnect
Fires when a WebSocket client disconnects.
Removes connectionId from DynamoDB and notifies room.
"""
import json, boto3, os
from datetime import datetime, timezone

dynamodb  = boto3.resource("dynamodb")
table     = dynamodb.Table(os.environ["CONNECTIONS_TABLE"])
apigw_url = os.environ["APIGW_ENDPOINT"]

def _get_apigw():
    return boto3.client(
        "apigatewaymanagementapi",
        endpoint_url=apigw_url
    )

def handler(event, context):
    connection_id = event["requestContext"]["connectionId"]

    # Fetch connection details before deleting
    resp = table.get_item(Key={"connectionId": connection_id})
    item = resp.get("Item", {})
    username = item.get("username", "Someone")
    room     = item.get("room", "general")

    # Delete from table
    table.delete_item(Key={"connectionId": connection_id})
    print(f"[DISCONNECT] {username} left #{room} ({connection_id})")

    # Notify other users in the same room
    remaining = table.scan(
        FilterExpression=boto3.dynamodb.conditions.Attr("room").eq(room)
    ).get("Items", [])

    leave_msg = json.dumps({
        "type":      "system",
        "content":   f"{username} has left the room",
        "username":  "System",
        "room":      room,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    })

    apigw = _get_apigw()
    for conn in remaining:
        try:
            apigw.post_to_connection(
                ConnectionId=conn["connectionId"],
                Data=leave_msg.encode()
            )
        except apigw.exceptions.GoneException:
            table.delete_item(Key={"connectionId": conn["connectionId"]})

    return {"statusCode": 200, "body": "Disconnected"}
