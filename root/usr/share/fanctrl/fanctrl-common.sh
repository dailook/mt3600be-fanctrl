#!/bin/sh
CONFIG_NAME="fanctrl"
CONFIG_SECTION="globals"
RUN_DIR="/var/run/fanctrl"
PID_FILE="$RUN_DIR/daemon.pid"
STATE_FILE="$RUN_DIR/state"
MANUAL_FILE="$RUN_DIR/manual_percent"
APPLY_FILE="$RUN_DIR/apply"
DEFAULT_ENABLED=0
DEFAULT_MODE="auto"
DEFAULT_START_TEMP=55
DEFAULT_WALL_TEMP=72
DEFAULT_CRITICAL_TEMP=82
DEFAULT_HYSTERESIS=3
DEFAULT_START_PERCENT=20
DEFAULT_MAX_PERCENT=100
DEFAULT_MANUAL_PERCENT=0
DEFAULT_POLL_INTERVAL=2
DEFAULT_AUTO_STRATEGY="curve"
DEFAULT_AUTO_TEMP_LOW=50
DEFAULT_AUTO_TEMP_MID=60
DEFAULT_AUTO_TEMP_HIGH=75
DEFAULT_AUTO_PWM_LOW=20
DEFAULT_AUTO_PWM_MID=50
DEFAULT_AUTO_PWM_HIGH=100

log_msg()        { logger -t fanctrl "$*"; }
ensure_run_dir() { mkdir -p "$RUN_DIR"; chmod 0755 "$RUN_DIR" 2>/dev/null || true; }
read_first_line(){ [ -r "$1" ] || return 1; sed -n '1p' "$1" 2>/dev/null; }
is_uint() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

clamp_int() {
	local value="$1" min="$2" max="$3"
	is_uint "$value" || value="$min"
	[ "$value" -lt "$min" ] && value="$min"
	[ "$value" -gt "$max" ] && value="$max"
	printf '%s\n' "$value"
}

load_config() {
	. /lib/functions.sh
	config_load "$CONFIG_NAME"
	config_get enabled        "$CONFIG_SECTION" enabled        "$DEFAULT_ENABLED"
	config_get mode           "$CONFIG_SECTION" mode           "$DEFAULT_MODE"
	config_get auto_strategy  "$CONFIG_SECTION" auto_strategy  "$DEFAULT_AUTO_STRATEGY"
	config_get start_temp     "$CONFIG_SECTION" start_temp     "$DEFAULT_START_TEMP"
	config_get wall_temp      "$CONFIG_SECTION" wall_temp      "$DEFAULT_WALL_TEMP"
	config_get critical_temp  "$CONFIG_SECTION" critical_temp  "$DEFAULT_CRITICAL_TEMP"
	config_get hysteresis     "$CONFIG_SECTION" hysteresis     "$DEFAULT_HYSTERESIS"
	config_get start_percent  "$CONFIG_SECTION" start_percent  "$DEFAULT_START_PERCENT"
	config_get max_percent    "$CONFIG_SECTION" max_percent    "$DEFAULT_MAX_PERCENT"
	config_get manual_percent "$CONFIG_SECTION" manual_percent "$DEFAULT_MANUAL_PERCENT"
	config_get poll_interval  "$CONFIG_SECTION" poll_interval  "$DEFAULT_POLL_INTERVAL"
	config_get auto_temp_low  "$CONFIG_SECTION" auto_temp_low  "$DEFAULT_AUTO_TEMP_LOW"
	config_get auto_temp_mid  "$CONFIG_SECTION" auto_temp_mid  "$DEFAULT_AUTO_TEMP_MID"
	config_get auto_temp_high "$CONFIG_SECTION" auto_temp_high "$DEFAULT_AUTO_TEMP_HIGH"
	config_get auto_pwm_low   "$CONFIG_SECTION" auto_pwm_low   "$DEFAULT_AUTO_PWM_LOW"
	config_get auto_pwm_mid   "$CONFIG_SECTION" auto_pwm_mid   "$DEFAULT_AUTO_PWM_MID"
	config_get auto_pwm_high  "$CONFIG_SECTION" auto_pwm_high  "$DEFAULT_AUTO_PWM_HIGH"

	enabled="$(clamp_int "$enabled" 0 1)"
	case "$mode" in auto|manual) ;; *) mode="$DEFAULT_MODE" ;; esac
	case "$auto_strategy" in curve|step) ;; *) auto_strategy="$DEFAULT_AUTO_STRATEGY" ;; esac
	
	start_temp="$(clamp_int "$start_temp" 35 85)"
	wall_temp="$(clamp_int "$wall_temp" 40 95)"
	critical_temp="$(clamp_int "$critical_temp" 43 105)"
	hysteresis="$(clamp_int "$hysteresis" 1 10)"
	start_percent="$(clamp_int "$start_percent" 0 100)"
	max_percent="$(clamp_int "$max_percent" 0 100)"
	manual_percent="$(clamp_int "$manual_percent" 0 100)"
	poll_interval="$(clamp_int "$poll_interval" 1 30)"
	auto_temp_low="$(clamp_int "$auto_temp_low" 0 100)"
	auto_temp_mid="$(clamp_int "$auto_temp_mid" 0 100)"
	auto_temp_high="$(clamp_int "$auto_temp_high" 0 100)"
	auto_pwm_low="$(clamp_int "$auto_pwm_low" 0 100)"
	auto_pwm_mid="$(clamp_int "$auto_pwm_mid" 0 100)"
	auto_pwm_high="$(clamp_int "$auto_pwm_high" 0 100)"

	[ "$wall_temp" -lt $((start_temp + 5)) ] && wall_temp=$((start_temp + 5))
	[ "$critical_temp" -lt $((wall_temp + 3)) ] && critical_temp=$((wall_temp + 3))
	[ "$max_percent" -lt "$start_percent" ] && max_percent="$start_percent"
}

get_temp_path() {
	local p
	for p in /sys/class/thermal/thermal_zone*/temp; do
		[ -r "$p" ] || continue
		case "$(read_first_line "${p%/temp}/type")" in
			cpu-thermal) printf '%s\n' "$p"; return 0 ;;
		esac
	done
	for p in /sys/class/thermal/thermal_zone*/temp; do
		[ -r "$p" ] && { printf '%s\n' "$p"; return 0; }
	done
	return 1
}
get_highest_temp_c() {
	local p raw cval max_val="" has_any=0
	# 1. thermal_zone
	for p in /sys/class/thermal/thermal_zone*/temp; do
		[ -r "$p" ] || continue
		raw="$(read_first_line "$p")"
		is_uint "$raw" || continue
		if [ "$raw" -ge 1000 ]; then cval=$((raw / 1000)); else cval="$raw"; fi
		has_any=1
		if [ -z "$max_val" ] || [ "$cval" -gt "$max_val" ]; then max_val="$cval"; fi
	done
	# 2. 所有 hwmon 的 temp*_input（含 mdio_bus 网口 PHY、wifi 等）
	for p in /sys/class/hwmon/hwmon*/temp*_input; do
		[ -r "$p" ] || continue
		raw="$(read_first_line "$p")"
		is_uint "$raw" || continue
		if [ "$raw" -ge 1000 ]; then cval=$((raw / 1000)); else cval="$raw"; fi
		has_any=1
		if [ -z "$max_val" ] || [ "$cval" -gt "$max_val" ]; then max_val="$cval"; fi
	done
	# 3. wifi 温度兜底（有些设备没有 hwmon 只有 mwctl）
	local w0 w1
	w0="$(wifi_temp_c 0 2>/dev/null || true)"
	if is_uint "$w0"; then
		has_any=1
		if [ -z "$max_val" ] || [ "$w0" -gt "$max_val" ]; then max_val="$w0"; fi
	fi
	w1="$(wifi_temp_c 1 2>/dev/null || true)"
	if is_uint "$w1"; then
		has_any=1
		if [ -z "$max_val" ] || [ "$w1" -gt "$max_val" ]; then max_val="$w1"; fi
	fi
	[ "$has_any" = "1" ] || return 1
	printf '%s\n' "$max_val"
}
get_cooling_device() {
	local dev typ
	for dev in /sys/class/thermal/cooling_device*; do
		[ -d "$dev" ] || continue
		typ="$(read_first_line "$dev/type")"
		[ "$typ" = "pwm-fan" ] && [ -w "$dev/cur_state" ] && { printf '%s\n' "$dev"; return 0; }
	done
	for dev in /sys/class/thermal/cooling_device*; do
		[ -w "$dev/cur_state" ] && { printf '%s\n' "$dev"; return 0; }
	done
	return 1
}
get_hwmon_dir() {
	local d name
	for d in /sys/class/hwmon/hwmon*; do
		[ -d "$d" ] || continue
		name="$(read_first_line "$d/name")"
		[ "$name" = "pwmfan" ] && { printf '%s\n' "$d"; return 0; }
	done
	for d in /sys/class/hwmon/hwmon*; do
		[ -d "$d" ] || continue
		[ -r "$d/fan1_input" ] && { printf '%s\n' "$d"; return 0; }
	done
	return 1
}
get_hwmon_pwm_path() {
	local hwmon
	hwmon="$(get_hwmon_dir)" || return 1
	[ -w "$hwmon/pwm1" ] || return 1
	printf '%s\n' "$hwmon/pwm1"
}
read_temperature_c() {
	local path="$1" raw
	raw="$(read_first_line "$path")" || return 1
	is_uint "$raw" || return 1
	if [ "$raw" -ge 1000 ]; then printf '%s\n' $((raw / 1000))
	else printf '%s\n' "$raw"; fi
}
read_pwm_state() {
	local cooling="$1" state max hwmon
	hwmon="$(get_hwmon_dir || true)"
	if [ -n "$hwmon" ] && [ -r "$hwmon/pwm1" ]; then
		state="$(read_first_line "$hwmon/pwm1")" || state=0
		is_uint "$state" || state=0
		printf '%s\n' $((state * 100 / 255)); return 0
	fi
	if [ -n "$cooling" ] && [ -r "$cooling/cur_state" ]; then
		state="$(read_first_line "$cooling/cur_state")" || state=0
		max="$(read_first_line "$cooling/max_state")"   || max=255
		is_uint "$state" || state=0
		is_uint "$max"   || max=255
		[ "$max" -le 0 ] && max=255
		printf '%s\n' $((state * 100 / max)); return 0
	fi
	echo 0
}
read_rpm() {
	local hwmon="$1" rpm
	if [ -n "$hwmon" ] && [ -r "$hwmon/fan1_input" ]; then
		rpm="$(read_first_line "$hwmon/fan1_input")"; is_uint "$rpm" || rpm=0
		printf '%s\n' "$rpm"; return 0
	fi
	if [ -r /proc/gl-hw-info/fan_speed ]; then
		rpm="$(read_first_line /proc/gl-hw-info/fan_speed)"; is_uint "$rpm" || rpm=0
		printf '%s\n' "$rpm"; return 0
	fi
	local d f
	for d in /sys/class/hwmon/hwmon*; do
		[ -d "$d" ] || continue
		for f in "$d"/fan*_input; do
			[ -r "$f" ] || continue
			rpm="$(read_first_line "$f")"; is_uint "$rpm" || rpm=0
			[ "$rpm" -gt 0 ] && { printf '%s\n' "$rpm"; return 0; }
		done
	done
	printf '0\n'; return 0
}
has_fan_tach() {
	local f v
	for f in /sys/class/hwmon/hwmon*/fan*_input; do
		[ -r "$f" ] || continue
		v="$(read_first_line "$f")"
		is_uint "$v" && return 0
	done
	if [ -r /proc/gl-hw-info/fan_speed ]; then
		v="$(read_first_line /proc/gl-hw-info/fan_speed)"
		is_uint "$v" && return 0
	fi
	return 1
}
percent_to_state() {
	local percent="$1" max_state="$2" state
	percent="$(clamp_int "$percent" 0 100)"
	is_uint "$max_state" || max_state=255
	[ "$max_state" -le 0 ] && max_state=255
	[ "$percent" -eq 0 ] && { printf '0\n'; return; }
	state=$((percent * max_state / 100))
	[ "$state" -lt 1 ] && state=1
	[ "$state" -gt "$max_state" ] && state="$max_state"
	printf '%s\n' "$state"
}
write_sysfs_value() {
	local path="$1" value="$2"
	[ -n "$path" ] && [ -w "$path" ] || return 1
	printf '%s\n' "$value" | tee "$path" >/dev/null
}
write_pwm_percent() {
	local cooling="$1" percent="$2" hwmon state
	percent="$(clamp_int "$percent" 0 100)"
	hwmon="$(get_hwmon_dir || true)"
	if [ -n "$hwmon" ] && [ -w "$hwmon/pwm1" ] && [ -w "$hwmon/pwm1_enable" ]; then
		printf '%s\n' "1" > "$hwmon/pwm1_enable" 2>/dev/null || true
		state=$((percent * 255 / 100))
		write_sysfs_value "$hwmon/pwm1" "$state" && return 0
	fi
	if [ -n "$cooling" ] && [ -w "$cooling/cur_state" ]; then
		local max_state
		max_state="$(read_first_line "$cooling/max_state")" || max_state=255
		state="$(percent_to_state "$percent" "$max_state")"
		write_sysfs_value "$cooling/cur_state" "$state" && return 0
	fi
	return 1
}
status_write() { local msg="$1"; ensure_run_dir; printf '%s\n' "$msg" > "$STATE_FILE"; }

stop_thermal_governor() {
	local zone hwmon
	for zone in /sys/class/thermal/thermal_zone*; do
		[ -d "$zone" ] || continue
		[ -w "$zone/policy" ] && printf '%s\n' "user_space" > "$zone/policy" 2>/dev/null || true
	done
	hwmon="$(get_hwmon_dir || true)"
	if [ -n "$hwmon" ] && [ -w "$hwmon/pwm1_enable" ]; then
		printf '%s\n' "1" > "$hwmon/pwm1_enable" 2>/dev/null || true
	fi
}
restore_thermal_governor() {
	local zone hwmon
	for zone in /sys/class/thermal/thermal_zone*; do
		[ -d "$zone" ] || continue
		[ -w "$zone/policy" ] && printf '%s\n' "step_wise" > "$zone/policy" 2>/dev/null || true
	done
	hwmon="$(get_hwmon_dir || true)"
	if [ -n "$hwmon" ] && [ -w "$hwmon/pwm1_enable" ]; then
		printf '%s\n' "2" > "$hwmon/pwm1_enable" 2>/dev/null || true
	fi
}

_fc_read_hwmon_name() {
	local d
	for d in /sys/class/hwmon/hwmon*; do
		[ -d "$d" ] || continue
		[ "$(read_first_line "$d/name")" = "$1" ] && { printf '%s' "$d"; return 0; }
	done
	return 1
}
_fc_read_thermal_type() {
	local d
	for d in /sys/class/thermal/thermal_zone*; do
		[ -d "$d" ] || continue
		[ "$(read_first_line "$d/type")" = "$1" ] && { printf '%s' "$d"; return 0; }
	done
	return 1
}
_wifi_temp_by_mwctl() {
	local wanted="$1" ifname temp
	command -v mwctl >/dev/null 2>&1 || return 1
	if [ -n "$wanted" ]; then
		temp="$(mwctl "$wanted" stat 2>/dev/null | awk '/CurrentTemperature/ {print $3}')"
		is_uint "$temp" && { printf '%s000\n' "$temp"; return 0; }
		return 1
	fi
	for ifname in ra0 rax0 rai0 ray0 rae0 raz0; do
		[ -e "/sys/class/net/$ifname" ] || continue
		temp="$(mwctl "$ifname" stat 2>/dev/null | awk '/CurrentTemperature/ {print $3}')"
		is_uint "$temp" && { printf '%s000\n' "$temp"; return 0; }
	done
	return 1
}
wifi_temp_path() {
	local idx="$1" path
	if [ "$idx" = "0" ]; then
		for name in mt7996_phy0.0 mt7990 MT7993_1_1 mt7993_ra0 ra0; do
			path="$(_fc_read_hwmon_name "$name")"
			[ -n "$path" ] && [ -r "$path/temp1_input" ] && { printf '%s\n' "$path/temp1_input"; return 0; }
		done
	else
		for name in mt7996_phy0.1 MT7993_1_2 mt7993_rai0 rai0; do
			path="$(_fc_read_hwmon_name "$name")"
			[ -n "$path" ] && [ -r "$path/temp1_input" ] && { printf '%s\n' "$path/temp1_input"; return 0; }
		done
	fi
	for name in mt7993 mtk_hwifi mt_wifi; do
		path="$(_fc_read_hwmon_name "$name")"
		[ -n "$path" ] && [ -r "$path/temp1_input" ] && { printf '%s\n' "$path/temp1_input"; return 0; }
	done
	for t in mt7993 mtk_hwifi mt_wifi wifi wlphy wlan; do
		path="$(_fc_read_thermal_type "$t")"
		[ -n "$path" ] && [ -r "$path/temp" ] && { printf '%s\n' "$path/temp"; return 0; }
	done
	return 1
}
wifi_temp_raw() {
	local idx="$1" path value ifname
	path="$(wifi_temp_path "$idx")"
	if [ -n "$path" ]; then
		value="$(read_first_line "$path")"
		if is_uint "$value" && [ "$value" -le 150000 ]; then
			printf '%s\n' "$value"; return 0
		fi
	fi
	if [ "$idx" = "0" ]; then
		for ifname in ra0 rax0; do
			value="$(_wifi_temp_by_mwctl "$ifname")"
			[ -n "$value" ] && { printf '%s\n' "$value"; return 0; }
		done
	else
		for ifname in rai0 ray0; do
			value="$(_wifi_temp_by_mwctl "$ifname")"
			[ -n "$value" ] && { printf '%s\n' "$value"; return 0; }
		done
	fi
	value="$(_wifi_temp_by_mwctl)"
	[ -n "$value" ] && { printf '%s\n' "$value"; return 0; }
	return 1
}
wifi_temp_c() {
	local idx="$1" raw
	raw="$(wifi_temp_raw "$idx")" || return 1
	is_uint "$raw" || return 1
	[ "$raw" -gt 1000 ] && printf '%s' $((raw / 1000)) || printf '%s' "$raw"
}
