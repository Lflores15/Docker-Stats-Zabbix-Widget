#!/bin/bash

# Set output file path
OUTPUT_FILE="${1:-/tmp/zabbix-log-monitor/docker-monitor.html}"
# Create directory if it doesn't exist
mkdir -p "$(dirname "$OUTPUT_FILE")"

# Build the entire HTML content in memory first
HTML_CONTENT=""

# Get current timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
# Add random component to ensure file changes
RANDOM_ID=$(date +%s%N | cut -b1-13)

# Start building HTML content
read -r -d '' HTML_HEADER << 'EOF'
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Docker Container Monitor</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            background: var(--bg-color, #f5f7fa);
            margin: 0; padding: 20px; color: var(--text-color, #333);
        }
        :root {
            --bg-color: #f5f7fa; --card-bg: white; --text-color: #333;
            --text-muted: #666; --border-color: #e9ecef; --header-bg: #495057; --hover-bg: #f8f9fa;
        }
        @media (prefers-color-scheme: dark) {
            :root {
                --bg-color: #1a1a1a; --card-bg: #2d2d2d; --text-color: #e0e0e0;
                --text-muted: #b0b0b0; --border-color: #404040; --header-bg: #383838; --hover-bg: #353535;
            }
        }
        .wrapper.theme-dark, .wrapper[data-theme="dark"], body.theme-dark, body[data-theme="dark"] {
            --bg-color: #0e1117; --card-bg: #161b22; --text-color: #f0f6fc;
            --text-muted: #8b949e; --border-color: #30363d; --header-bg: #21262d; --hover-bg: #21262d;
        }
        .container {
            max-width: 1400px; margin: 0 auto; background: var(--card-bg);
            border-radius: 8px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); overflow: hidden;
        }
        .header {
            background: var(--card-bg); color: var(--text-color); padding: 20px;
            text-align: center; border-bottom: 1px solid var(--border-color);
        }
        .header h1 { font-size: 2em; margin-bottom: 5px; font-weight: 500; color: var(--text-color); }
        .header p { color: var(--text-muted); margin: 5px 0; font-size: 0.9em; }
        .table-container { padding: 20px; }
        table { width: 100%; border-collapse: collapse; background: var(--card-bg); table-layout: auto; }
        th {
            background: var(--header-bg); color: var(--text-color); padding: 12px;
            text-align: left; font-weight: 500; font-size: 0.9em; white-space: nowrap;
        }
        td {
            padding: 12px; border-bottom: 1px solid var(--border-color);
            color: var(--text-color); word-wrap: break-word; max-width: 200px;
        }
        td:first-child { min-width: 150px; max-width: 250px; }
        tr:hover { background-color: var(--hover-bg); }
        .container-name { font-weight: 600; color: var(--text-color); }
        .image-tag {
            background-color: var(--border-color); color: var(--text-color);
            padding: 2px 6px; border-radius: 4px; font-size: 1.0em; font-family: monospace;
        }
        .status-badge {
            display: inline-block; padding: 4px 8px; border-radius: 12px;
            font-size: 0.8em; font-weight: 500;
        }
        .status-running { background-color: #d4edda; color: #155724; }
        .status-stopped { background-color: #f8d7da; color: #721c24; }
        .status-paused { background-color: #fff3cd; color: #856404; }
        .progress-bar {
            background-color: var(--border-color); border-radius: 4px;
            height: 6px; margin-top: 4px; overflow: hidden;
        }
        .progress-fill { height: 100%; border-radius: 4px; }
        .progress-low { background: #28a745; }
        .progress-medium { background: #ffc107; }
        .progress-high { background: #dc3545; }
        .group-header {
            background: var(--header-bg); font-weight: 600; color: var(--text-color);
            border-left: 4px solid var(--group-status-color);
        }
        .group-header.all-running { --group-status-color: #28a745; }
        .group-header.mixed-status { --group-status-color: #ffc107; }
        .group-header.all-stopped { --group-status-color: #dc3545; }
        .group-header.standalone { --group-status-color: #6c757d; }
        .no-containers { text-align: center; padding: 60px 20px; color: var(--text-muted); }
        @media (max-width: 768px) {
            .header h1 { font-size: 1.5em; }
            table { font-size: 0.85em; }
            th, td { padding: 8px 6px; }
        }
    </style>
    <script>
        document.addEventListener('DOMContentLoaded', function() {
            try {
                var parentDoc = window.parent.document;
                var zabbixWrapper = parentDoc.querySelector('.wrapper');
                if (zabbixWrapper) {
                    var themeClass = zabbixWrapper.className.match(/theme-\w+/);
                    if (themeClass) document.body.className = themeClass[0];
                    var dataTheme = zabbixWrapper.getAttribute('data-theme');
                    if (dataTheme) document.body.setAttribute('data-theme', dataTheme);
                }
            } catch (e) {
                console.log('Using system theme preference - not embedded in Zabbix');
            }
        });
    </script>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>Docker Container Monitor</h1>
            <p>Data Generated: TIMESTAMP_PLACEHOLDER</p>
        </div>
        <div class="table-container">
            <table>
                <thead>
                    <tr>
                        <th>Container</th><th>Status</th><th>Image</th><th>CPU Usage</th>
                        <th>Memory Usage</th><th>Network I/O</th><th>Uptime</th><th>Ports</th>
                    </tr>
                </thead>
                <tbody>
EOF

# Replace timestamp placeholder
HTML_CONTENT="${HTML_HEADER//TIMESTAMP_PLACEHOLDER/$TIMESTAMP}"

# Process all containers and build table rows
declare -A container_groups
declare -A container_data
declare -A group_display_names

# Collect container data
container_names=()
declare -A container_networks
declare -A network_containers

while IFS='|' read -r name status_full image ports; do
    if [ -n "$name" ]; then
        container_names+=("$name")
        container_data["$name"]="$status_full|$image|$ports"

        # Get networks for this container to help with grouping
        networks=$(docker inspect "$name" --format '{{range $net, $conf := .NetworkSettings.Networks}}{{$net}} {{end}}' 2>/dev/null | tr ' ' '\n' | grep -v '^$' | grep -v '^bridge$' | sort -u)
        container_networks["$name"]="$networks"

        # Build reverse mapping of networks to containers
        while read -r network; do
            if [ -n "$network" ]; then
                if [ -z "${network_containers[$network]}" ]; then
                    network_containers["$network"]="$name"
                else
                    network_containers["$network"]="${network_containers[$network]} $name"
                fi
            fi
        done <<< "$networks"
    fi
done < <(docker ps -a --format "{{.Names}}|{{.Status}}|{{.Image}}|{{.Ports}}" 2>/dev/null)

# Second pass: Enhanced grouping logic
for name in "${container_names[@]}"; do
    project="standalone"

    # First try Docker Compose labels (most reliable)
    compose_project=$(docker inspect "$name" --format '{{index .Config.Labels "com.docker.compose.project"}}' 2>/dev/null)
    if [ -n "$compose_project" ] && [ "$compose_project" != "<no value>" ]; then
        project="$compose_project"
    else
        # Check for Docker Compose naming pattern (project-service-number)
        if [[ "$name" =~ ^([^-]+)-(.+)-[0-9]+$ ]]; then
            project="${BASH_REMATCH[1]}"
        # Check for Docker Compose naming pattern (project_service_number)
        elif [[ "$name" =~ ^([^_]+)_(.+)_[0-9]+$ ]]; then
            project="${BASH_REMATCH[1]}"
        # Check for underscore separated pattern (project_service)
        elif [[ "$name" =~ ^([^_]+)_(.+)$ ]]; then
            project="${BASH_REMATCH[1]}"
        # Check for dash separated pattern (project-service)
        elif [[ "$name" =~ ^([^-]+)-(.+)$ ]]; then
            project="${BASH_REMATCH[1]}"
        # If no clear pattern, check if container shares custom networks with others
        else
            networks="${container_networks[$name]}"
            if [ -n "$networks" ]; then
                while read -r network; do
                    if [ -n "$network" ]; then
                        # Get other containers on this network
                        network_peers="${network_containers[$network]}"
                        peer_count=$(echo "$network_peers" | wc -w)
                        if [ "$peer_count" -gt 1 ]; then
                            # Use network name as project (clean it up)
                            project=$(echo "$network" | sed 's/_default$//' | sed 's/_network$//' | sed 's/-network$//')
                            break
                        fi
                    fi
                done <<< "$networks"
            fi
        fi
    fi

    # Add to group
    if [ "$project" = "standalone" ]; then
        if [ -z "${container_groups[standalone]}" ]; then
            container_groups["standalone"]="$name"
            group_display_names["standalone"]="Standalone Containers"
        else
            container_groups["standalone"]="${container_groups[standalone]} $name"
        fi
    else
        if [ -z "${container_groups[$project]}" ]; then
            container_groups["$project"]="$name"
            group_display_names["$project"]=$(echo "$project" | sed 's/[-_]/ /g' | sed 's/\b\w/\U&/g')
        else
            container_groups["$project"]="${container_groups[$project]} $name"
        fi
    fi
done

# Generate table rows for each group
for group in $(printf '%s\n' "${!container_groups[@]}" | sort); do
    if [ -n "${container_groups[$group]}" ]; then
        # Count running containers for group status
        running_count=0
        total_count=0
        for name in ${container_groups[$group]}; do
            IFS='|' read -r status_full _ _ <<< "${container_data[$name]}"
            status=$(echo "$status_full" | sed 's/^Up .*/running/' | sed 's/^Exited .*/exited/')
            total_count=$((total_count + 1))
            if [ "$status" = "running" ]; then
                running_count=$((running_count + 1))
            fi
        done

        # Determine group status
        if [ "$group" = "standalone" ]; then
            header_class="group-header standalone"
        elif [ $running_count -eq $total_count ]; then
            header_class="group-header all-running"
        elif [ $running_count -eq 0 ]; then
            header_class="group-header all-stopped"
        else
            header_class="group-header mixed-status"
        fi

        # Add group header
        HTML_CONTENT+="                    <tr class=\"$header_class\">
                        <td colspan=\"8\">${group_display_names[$group]}</td>
                    </tr>
"

        # Process containers in this group
        for name in ${container_groups[$group]}; do
            IFS='|' read -r status_full image ports <<< "${container_data[$name]}"

            # Clean status
            status=$(echo "$status_full" | sed 's/^Up .*/running/' | sed 's/^Exited .*/stopped/' | sed 's/^Created.*/created/' | sed 's/^Paused.*/paused/')

            # Get stats for running containers
            if [ "$status" = "running" ]; then
                stats=$(timeout 3 docker stats --no-stream --format "{{.CPUPerc}}|{{.MemUsage}}|{{.NetIO}}" "$name" 2>/dev/null || echo "0.00%|N/A|N/A")
                IFS='|' read -r cpu memory netio <<< "$stats"
                uptime_info=$(docker ps --filter "name=^${name}$" --format "{{.Status}}" 2>/dev/null)
                uptime=$(echo "$uptime_info" | sed 's/Up //' | sed 's/ (.*)//' | head -c 20)

                # Extract CPU percentage for progress bar
                cpu_num=$(echo "$cpu" | sed 's/%//')
                if [[ "$cpu_num" =~ ^[0-9]+\.?[0-9]*$ ]]; then
                    cpu_int=$(echo "$cpu_num" | cut -d. -f1)
                    if [ "$cpu_int" -gt 80 ]; then
                        cpu_class="progress-high"
                    elif [ "$cpu_int" -gt 50 ]; then
                        cpu_class="progress-medium"
                    else
                        cpu_class="progress-low"
                    fi
                    cpu_display="<div>$cpu</div><div class=\"progress-bar\"><div class=\"progress-fill $cpu_class\" style=\"width: $cpu_num%\"></div></div>"
                else
                    cpu_display="<div>$cpu</div>"
                fi

                # Extract memory usage for progress bar
                if [[ "$memory" =~ ([0-9.]+)([KMGT]?iB)[[:space:]]*\/[[:space:]]*([0-9.]+)([KMGT]?iB) ]]; then
                    used="${BASH_REMATCH[1]}"
                    used_unit="${BASH_REMATCH[2]}"
                    total="${BASH_REMATCH[3]}"
                    total_unit="${BASH_REMATCH[4]}"

                    # Convert to same units and calculate percentage
                    if [ "$used_unit" = "$total_unit" ]; then
                        # Same units - direct calculation
                        mem_percent=$(awk "BEGIN {printf \"%.1f\", ($used / $total) * 100}")
                    elif [ "$used_unit" = "MiB" ] && [ "$total_unit" = "GiB" ]; then
                        # Convert MiB to GiB
                        used_gb=$(awk "BEGIN {printf \"%.3f\", $used / 1024}")
                        mem_percent=$(awk "BEGIN {printf \"%.1f\", ($used_gb / $total) * 100}")
                    elif [ "$used_unit" = "KiB" ] && [ "$total_unit" = "MiB" ]; then
                        # Convert KiB to MiB
                        used_mb=$(awk "BEGIN {printf \"%.3f\", $used / 1024}")
                        mem_percent=$(awk "BEGIN {printf \"%.1f\", ($used_mb / $total) * 100}")
                    elif [ "$used_unit" = "KiB" ] && [ "$total_unit" = "GiB" ]; then
                        # Convert KiB to GiB
                        used_gb=$(awk "BEGIN {printf \"%.6f\", $used / 1048576}")
                        mem_percent=$(awk "BEGIN {printf \"%.1f\", ($used_gb / $total) * 100}")
                    else
                        # Fallback - assume reasonable percentage
                        mem_percent="50.0"
                    fi

                    # Determine color based on percentage
                    mem_percent_int=$(echo "$mem_percent" | cut -d. -f1)
                    if [ "$mem_percent_int" -gt 80 ]; then
                        mem_class="progress-high"
                    elif [ "$mem_percent_int" -gt 60 ]; then
                        mem_class="progress-medium"
                    else
                        mem_class="progress-low"
                    fi
                    memory_display="<div>$memory</div><div class=\"progress-bar\"><div class=\"progress-fill $mem_class\" style=\"width: ${mem_percent}%\"></div></div>"
                else
                    memory_display="<div>$memory</div>"
                fi
            else
                cpu="0.00%"
                memory="N/A"
                netio="N/A"
                uptime="Stopped"
                cpu_display="<div>$cpu</div>"
                memory_display="<div>$memory</div>"
            fi

            # Clean image name
            clean_image=$(echo "$image" | sed 's|.*/||' | cut -c1-35)
            if [ ${#image} -gt 35 ]; then
                clean_image="${clean_image}..."
            fi

            # Format ports
            if [ -n "$ports" ] && [ "$ports" != "" ]; then
                formatted_ports=$(echo "$ports" | sed 's/0.0.0.0://g' | sed 's/->[^,]*/*/g' | cut -d',' -f1,2 | sed 's/,/, /g' | head -c 20)
            else
                formatted_ports="None"
            fi

            # Status badge
            case "$status" in
                "running") status_class="status-running"; status_text="Running" ;;
                "stopped"|"exited") status_class="status-stopped"; status_text="Stopped" ;;
                "paused") status_class="status-paused"; status_text="Paused" ;;
                *) status_class="status-stopped"; status_text="Unknown" ;;
            esac

            # Add container row
            HTML_CONTENT+="                    <tr>
                        <td><div class=\"container-name\">$name</div></td>
                        <td><span class=\"status-badge $status_class\">$status_text</span></td>
                        <td><span class=\"image-tag\">$clean_image</span></td>
                        <td>$cpu_display</td>
                        <td>$memory_display</td>
                        <td>$netio</td>
                        <td>$uptime</td>
                        <td>$formatted_ports</td>
                    </tr>
"
        done
    fi
done

# Check if no containers exist
if [ ${#container_names[@]} -eq 0 ]; then
    HTML_CONTENT+="                </tbody>
            </table>
            <div class=\"no-containers\">
                <div style=\"font-size: 3em; margin-bottom: 20px; opacity: 0.3;\">Docker</div>
                <h3>No Docker containers found</h3>
                <p>Start some containers to see them appear here</p>
            </div>
"
else
    HTML_CONTENT+="                </tbody>
            </table>
"
fi

# Close HTML
HTML_CONTENT+="        </div>
    </div>
    <!-- Generated: $RANDOM_ID -->
</body>
</html>"

# Write complete HTML content atomically - no temp file needed!
echo "$HTML_CONTENT" > "$OUTPUT_FILE"

# Output the file path for Zabbix to read
echo "$OUTPUT_FILE"
