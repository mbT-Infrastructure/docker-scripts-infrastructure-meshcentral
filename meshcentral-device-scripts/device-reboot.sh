#!/usr/bin/env bash
set -e

DEVICE=""

# help message
for ARGUMENT in "$@"; do
    if [ "$ARGUMENT" == "-h" ] || [ "$ARGUMENT" == "--help" ]; then
        echo "usage: $(basename "$0") [ARGUMENT]"
        echo "Reboot a device connected to MeshCentral."
        echo "Make sure following environment variables are set:"
        echo "    SERVER_URL, SERVER_USERNAME, SERVER_PASSWORD"
        echo "ARGUMENT can be"
        echo "    --device DEVICE The device name."
        exit
    fi
done

# check arguments
while [[ -n "$1" ]]; do
    if [[ "$1" == "--device" ]]; then
        shift
        DEVICE="$1"
    else
        echo "Unknown argument: \"$1\""
        exit 1
    fi
    shift
done

cd /opt/meshcentral/node_modules/meshcentral

if [[ "$SKIP_REBOOT" == "true" ]]; then
    echo "SKIP_REBOOT is set to true. Skip reboot of \"${DEVICE}\"."
    exit
fi

echo "Reboot \"${DEVICE}\""
DEVICE_ID="$(node meshctrl --loginuser "$SERVER_USERNAME" \
        --loginpass "$SERVER_PASSWORD" --url "$SERVER_URL" \
        ListDevices --json | node -e '
    const name = process.argv[1].toLowerCase();
    let devices;
    try { devices = JSON.parse(require("fs").readFileSync(0, "utf8")); }
    catch (e) { console.error("Failed to list MeshCentral devices."); process.exit(1); }
    const matches = devices.filter((d) => typeof d.name === "string" && d.name.toLowerCase() === name);
    if (matches.length !== 1) {
        console.error(matches.length ? "Multiple devices found with name \"" + name + "\": " + matches.map((d) => d._id).join(", ") : "No device found with name \"" + name + "\".");
        process.exit(1);
    }
    console.log(matches[0]._id.split("/").pop());
' -- "$DEVICE")"
node meshctrl --loginuser "$SERVER_USERNAME" --loginpass "$SERVER_PASSWORD" \
    --url "$SERVER_URL" RunCommand --id "$DEVICE_ID" --run reboot
for ATTEMPT in {1..60}; do
    sleep 10
    ONLINE_STATUS="$(node meshctrl --loginuser "$SERVER_USERNAME" \
        --loginpass "$SERVER_PASSWORD" --url "$SERVER_URL" \
        ListDevices --filterid "$DEVICE_ID" --csv | \
    sed "s|^\([^,]*,\)\{5\}\([^\"]*\)\(,[^,]*\)\{1\}|\2|")"
    if [[ "$ONLINE_STATUS" != 1 ]]; then
        echo "Attempt ${ATTEMPT}: Device not online."
    else
        echo "Attempt ${ATTEMPT}: Device online."
        break;
    fi
done
