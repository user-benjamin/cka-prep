#!/bin/bash

# JSONPath Lab Checker
# This script compares user-provided JSONPath expressions against known correct ones.

NAMESPACE="jsonpath-lab"
ANSWERS_FILE="answers.txt"

if [ ! -f "$ANSWERS_FILE" ]; then
    echo "Error: $ANSWERS_FILE not found."
    echo "Please create a file named $ANSWERS_FILE and put one JSONPath expression per line."
    exit 1
fi

# Array of tasks: "Resource Type" "Resource Name" "Correct JSONPath" "Description"
tasks=(
    "pods" "" "{.items[*].metadata.name}" "Pod Names"
    "pod" "web-server" "{.spec.containers[*].image}" "Container Images"
    "pod" "web-server" "{.spec.containers[?(@.name=='nginx')].ports[0].containerPort}" "Port Extraction"
    "pod" "db-server" "{.spec.containers[0].env[?(@.name=='POSTGRES_PASSWORD')].value}" "Env Variable"
    "pod" "db-server" "{.metadata.labels}" "Labels"
    "service" "db-service" "{.spec.type}" "Service Type"
    "service" "db-service" "{.spec.ports[0].nodePort}" "NodePort"
    "deployment" "auth-deployment" "{.spec.template.spec.containers[*].name}" "Deployment Containers"
    "deployment" "auth-deployment" "{.spec.template.spec.containers[?(@.name=='auth-app')].resources.limits.cpu}" "Resource Limits"
    "configmap" "app-config" "{.data.ui\\.properties}" "ConfigMap Key Lookup"
    "namespace" "$NAMESPACE" "{.metadata.labels.purpose}" "Namespace Labels"
    "nodes" "" "{.items[*].metadata.name}" "Node Names"
    "nodes" "" "{.items[0].status.addresses[?(@.type=='InternalIP')].address}" "Node IP"
    "nodes" "" "{.items[*].status.nodeInfo.osImage}" "Node OS"
    "pods" "" "{.items[?(@.metadata.labels.tier=='frontend')].metadata.name}" "Filtering by Label"
    "deployment" "auth-deployment" "{.spec.replicas}" "Replica Count"
    "pod" "web-server" "{.metadata.uid}" "Pod UID"
    "secret" "app-secret" "{.metadata.creationTimestamp}" "Secret Creation"
    "pods" "" "{range .items[*]}{range .spec.containers[*]}{.name}{\"\\n\"}{end}{end}" "Nested Loops"
    "pod" "web-server" "{.status.phase}" "Pod Status"
)

echo "--- JSONPath Lab Checker ---"
echo "Running against namespace: $NAMESPACE"
echo

score=0
total=20

normalize_scalar() {
    printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

normalize_collection() {
    printf '%s' "$1" |
        awk '{ for (i = 1; i <= NF; i++) print $i }' |
        sort |
        paste -sd ' ' -
}

is_collection_task() {
    case "$1" in
        1|2|5|8|12|14|15|19) return 0 ;;
        *) return 1 ;;
    esac
}

for ((i=0; i<total; i++)); do
    task_num=$((i + 1))
    line_idx=$((i + 1))

    # Extract task details
    res_type=${tasks[$((i * 4))]}
    res_name=${tasks[$((i * 4 + 1))]}
    correct_path=${tasks[$((i * 4 + 2))]}
    description=${tasks[$((i * 4 + 3))]}

    # Get user path from answers.txt without interpreting JSONPath quotes or escapes.
    user_path=$(sed -n "${line_idx}p" "$ANSWERS_FILE")
    user_path="${user_path%$'\r'}"
    user_path=$(printf '%s' "$user_path" | sed 's/^[[:blank:]]*//; s/[[:blank:]]*$//')

    if [ -z "$user_path" ]; then
        echo "Task $task_num: [MISSING] $description"
        continue
    fi

    # Construct kubectl command
    if [ -z "$res_name" ]; then
        # Collection resource
        cmd_base="kubectl get $res_type -n $NAMESPACE"
        # Special case for nodes (not namespaced)
        if [ "$res_type" == "nodes" ]; then
            cmd_base="kubectl get nodes"
        fi
    else
        # Individual resource
        cmd_base="kubectl get $res_type $res_name -n $NAMESPACE"
        # Special case for namespace resource itself
        if [ "$res_type" == "namespace" ]; then
            cmd_base="kubectl get namespace $res_name"
        fi
    fi

    # Run both and compare
    user_out=$($cmd_base -o jsonpath="$user_path" 2>/dev/null)
    correct_out=$($cmd_base -o jsonpath="$correct_path" 2>/dev/null)

    if is_collection_task "$task_num"; then
        user_out_normalized=$(normalize_collection "$user_out")
        correct_out_normalized=$(normalize_collection "$correct_out")
    else
        user_out_normalized=$(normalize_scalar "$user_out")
        correct_out_normalized=$(normalize_scalar "$correct_out")
    fi

    if [ "$user_out_normalized" == "$correct_out_normalized" ] && [ -n "$user_out_normalized" ]; then
        echo "Task $task_num: [PASS] $description"
        score=$((score + 1))
    else
        echo "Task $task_num: [FAIL] $description"
        echo "  Expected output (example): $correct_out"
        echo "  Your output: $user_out"
        if [ -z "$user_out" ]; then
            echo "  (Check if your JSONPath is valid and the resource exists)"
        fi
    fi
done

echo
echo "Final Score: $score / $total"
if [ $score -eq $total ]; then
    echo "Excellent! You are a JSONPath master."
fi
