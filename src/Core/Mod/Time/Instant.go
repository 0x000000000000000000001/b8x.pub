package Core_Mod_Time_Instant

import (
	"fmt"
	"math"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

func _ToIsoString(ms float64) string {
	totalMs := int64(ms)
	sec := totalMs / 1000
	msec := totalMs % 1000
	if msec < 0 {
		sec--
		msec += 1000
	}
	t := time.Unix(sec, msec*int64(time.Millisecond)).UTC()
	return fmt.Sprintf("%04d-%02d-%02dT%02d:%02d:%02d.%03dZ",
		t.Year(), int(t.Month()), t.Day(), t.Hour(), t.Minute(), t.Second(), msec)
}

func _ToHumanParisDate(ms float64) string {
	sec := int64(math.Floor(ms / 1000.0))
	t := time.Unix(sec, 0).In(getParisLocation())
	return fmt.Sprintf("%d %s %d à %02d:%02d",
		t.Day(), frenchMonths[int(t.Month())], t.Year(), t.Hour(), t.Minute())
}

func _ToSendyScheduleDate(ms float64) string {
	sec := int64(math.Floor(ms / 1000.0))
	t := time.Unix(sec, 0).In(getParisLocation())
	return t.Format("2006-01-02 15:04:05")
}

func _ParseIsoString(just func(float64) any, nothing any, str string) any {
	m := isoRegexp.FindStringSubmatch(str)
	if m == nil {
		return nothing
	}
	year, _ := strconv.Atoi(m[1])
	month, _ := strconv.Atoi(m[2])
	day, _ := strconv.Atoi(m[3])
	hasTime := m[4] != ""
	hour, minute, second, msec := 0, 0, 0, 0
	if hasTime {
		hour, _ = strconv.Atoi(m[4])
		minute, _ = strconv.Atoi(m[5])
		if m[6] != "" {
			second, _ = strconv.Atoi(m[6])
		}
		if m[7] != "" {
			frac := m[7]
			if len(frac) > 3 {
				frac = frac[:3]
			}
			for len(frac) < 3 {
				frac += "0"
			}
			msec, _ = strconv.Atoi(frac)
		}
	}
	if month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59 || second > 59 {
		return nothing
	}
	var loc *time.Location
	offset := m[8]
	switch {
	case strings.EqualFold(offset, "Z") || !hasTime:
		loc = time.UTC
	case offset == "":
		loc = time.Local
	default:
		sign := 1
		if offset[0] == '-' {
			sign = -1
		}
		rest := strings.ReplaceAll(offset[1:], ":", "")
		if len(rest) != 4 {
			return nothing
		}
		oh, err1 := strconv.Atoi(rest[:2])
		om, err2 := strconv.Atoi(rest[2:])
		if err1 != nil || err2 != nil || oh > 23 || om > 59 {
			return nothing
		}
		loc = time.FixedZone("", sign*(oh*3600+om*60))
	}
	t := time.Date(year, time.Month(month), day, hour, minute, second, msec*int(time.Millisecond), loc)
	return just(float64(t.UnixMilli()))
}

func _ParseParisTime(just func(string) any, nothing any, year int64, month int64, day int64, hour int64, minute int64) any {
	if month < 1 || month > 12 || day < 1 || day > 31 || hour < 0 || hour > 23 || minute < 0 || minute > 59 {
		return nothing
	}
	asUTC := time.Date(int(year), time.Month(month), int(day), int(hour), int(minute), 0, 0, time.UTC)
	_, offsetSec := asUTC.In(getParisLocation()).Zone()
	loc := time.FixedZone("", offsetSec)
	t := time.Date(int(year), time.Month(month), int(day), int(hour), int(minute), 0, 0, loc).UTC()
	return just(fmt.Sprintf("%04d-%02d-%02dT%02d:%02d:%02d.000Z",
		t.Year(), int(t.Month()), t.Day(), t.Hour(), t.Minute(), t.Second()))
}

// ---------------------------------------------------------------------------
// Timezone & ECMAScript ISO parsing helpers (legacy JS Instant.js compatibility)
//
// Exists so b8x can keep multiple FFI backends (.js, .go, .php, .rs) side by
// side with exact ECMAScript Date.parse / Instant.js parity as a multi-target
// PureScript universality demo (never a constraint in a real single-target
// Go project).
// ---------------------------------------------------------------------------

var (
	parisOnce sync.Once
	parisLoc  *time.Location
	isoRegexp = regexp.MustCompile(`^(\d{4})-(\d{2})-(\d{2})(?:[Tt ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?([Zz]|[+-]\d{2}:?\d{2})?)?$`)
)

func getParisLocation() *time.Location {
	parisOnce.Do(func() {
		loc, err := time.LoadLocation("Europe/Paris")
		if err != nil {
			loc = time.FixedZone("CET", 3600)
		}
		parisLoc = loc
	})
	return parisLoc
}

var frenchMonths = [13]string{
	"",
	"janvier",
	"février",
	"mars",
	"avril",
	"mai",
	"juin",
	"juillet",
	"août",
	"septembre",
	"octobre",
	"novembre",
	"décembre",
}
