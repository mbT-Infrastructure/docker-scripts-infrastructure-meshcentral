#!/usr/bin/env bash
set -e

DEVICE=""
FILE=""
TARGET=""

# help message
for ARGUMENT in "$@"; do
    if [ "$ARGUMENT" == "-h" ] || [ "$ARGUMENT" == "--help" ]; then
        echo "usage: $(basename "$0") [ARGUMENT]"
        echo "Upload a file to a device connected to MeshCentral."
        echo "Make sure following environment variables are set:"
        echo "    SERVER_URL, SERVER_USERNAME, SERVER_PASSWORD"
        echo "ARGUMENT can be"
        echo "    --device DEVICE The device name."
        echo "    --file FILE The path of the file to upload."
        echo "    --target TARGET The target folder path to upload the file to."
        exit
    fi
done

# check arguments
while [[ -n "$1" ]]; do
    if [[ "$1" == "--device" ]]; then
        shift
        DEVICE="$1"
    elif [[ "$1" == "--file" ]]; then
        shift
        FILE="$1"
    elif [[ "$1" == "--target" ]]; then
        shift
        TARGET="$1"
    else
        echo "Unknown argument: \"$1\""
        exit 1
    fi
    shift
done

if [[ -f "$FILE" ]]; then
    FILE="$(realpath "$FILE")"
else
    echo "File \"${FILE}\" not found"
fi

cd /opt/meshcentral/node_modules/meshcentral

echo "Upload file \"${FILE}\" to \"${TARGET}\" on \"${DEVICE}\"."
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
for ATTEMPT in {1..10}; do
    UPLOAD_RESULT=\"$(node meshctrl --loginuser "$SERVER_USERNAME" --loginpass "$SERVER_PASSWORD" \
        --url "$SERVER_URL" Upload --id "$DEVICE_ID" --file "$FILE" \
        --target "$TARGET")\"
    if [[ "$UPLOAD_RESULT" != *'Upload done'* ]]; then
        echo "Attempt ${ATTEMPT}: Failed to upload file."
        echo "$UPLOAD_RESULT"
        if [[ "$ATTEMPT" -eq 10 ]]; then
            exit 1
        fi
        sleep 5
    else
        break;
    fi
done
