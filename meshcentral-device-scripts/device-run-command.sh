#!/usr/bin/env bash
set -e

COMMAND=""
DEVICE=""
WORKING_DIR="${TMPDIR:-/tmp}/temp-$(basename "$0")-$BASHPID"

function cleanup {
    rm -f -r "$WORKING_DIR"
}
trap cleanup EXIT

# help message
for ARGUMENT in "$@"; do
    if [ "$ARGUMENT" == "-h" ] || [ "$ARGUMENT" == "--help" ]; then
        echo "usage: $(basename "$0") [ARGUMENT]"
        echo "Run a command on a device connected to MeshCentral."
        echo "Make sure following environment variables are set:"
        echo "    SERVER_URL, SERVER_USERNAME, SERVER_PASSWORD"
        echo "ARGUMENT can be"
        echo "    --command COMMAND The command to execute."
        echo "    --device DEVICE The device name."
        exit
    fi
done

# check arguments
while [[ -n "$1" ]]; do
    if [[ "$1" == "--command" ]]; then
        shift
        COMMAND="$1"
    elif [[ "$1" == "--device" ]]; then
        shift
        DEVICE="$1"
    else
        echo "Unknown argument: \"$1\""
        exit 1
    fi
    shift
done

cd /opt/meshcentral/node_modules/meshcentral

echo "Run command on \"${DEVICE}\"."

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

mkdir --mode=700 "$WORKING_DIR"

mkfifo "$WORKING_DIR/output"
node meshctrl --loginuser "$SERVER_USERNAME" --loginpass "$SERVER_PASSWORD" \
    --url "$SERVER_URL" RunCommand --id "$DEVICE_ID" --reply --run \
    "bash -c '( ${COMMAND[*]//"'"/"'\''"} ) || echo -n failedRunCommand'" \
        | tee "${WORKING_DIR}/output" &
tail --lines 1 < "${WORKING_DIR}/output" \
    | grep --invert-match --silent failedRunCommand
