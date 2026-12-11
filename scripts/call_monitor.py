import subprocess
import json
import sys
import re

# Start dbus-monitor to watch for notification system calls
process = subprocess.Popen(
    ["dbus-monitor", "interface='org.freedesktop.Notifications'"],
    stdout=subprocess.PIPE,
    stderr=subprocess.DEVNULL,
    text=True
)

current_app = ""
lines_buffer = []

def parse_notification(buffer_text):
    # Match the sender and notification text patterns
    # Format: string "discord" \n ... string "Name" \n string "Message"
    strings = re.findall(r'string "(.*?)"', buffer_text)
    
    if len(strings) >= 3 and strings[0] == "discord":
        caller_name = strings[1]
        message = strings[2]
        
        # Check if the notification text indicates a call
        if "started a call" in message or "incoming call" in message.lower():
            event = {
                "status": "incoming",
                "caller": caller_name,
                "app": "discord"
            }
            print(json.dumps(event), flush=True)

for line in iter(process.stdout.readline, ""):
    # If a new method call starts, evaluate the last block
    if "method call" in line or "signal" in line:
        full_block = "".join(lines_buffer)
        
        # Handle incoming notifications
        if "member=Notify" in full_block:
            parse_notification(full_block)
            
        # Handle missed calls or accepted calls (CloseNotification)
        elif "member=CloseNotification" in full_block or "member=NotificationClosed" in full_block:
            # Tell your Dynamic Island to shrink back down
            event = {"status": "closed", "app": "discord"}
            print(json.dumps(event), flush=True)
            
        lines_buffer = [line]
    else:
        lines_buffer.append(line)
