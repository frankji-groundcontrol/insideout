package roadmaptime

import (
	"sync"
	"time"
	_ "time/tzdata" // the server image carries no zone files
)

// A due date is a calendar day, stored as an instant whose UTC date it is. A
// task is late once that day is over where its workspace is.

var zones sync.Map // name → *time.Location

// Zone is the named time zone, UTC when there is none by that name.
func Zone(name string) *time.Location {
	if z, ok := zones.Load(name); ok {
		return z.(*time.Location)
	}
	z, err := time.LoadLocation(name)
	if err != nil {
		return time.UTC
	}
	zones.Store(name, z)
	return z
}

// Day is a deadline's calendar day, at midnight UTC.
func Day(deadline time.Time) time.Time {
	return deadline.UTC().Truncate(24 * time.Hour)
}

// DaysLeft counts the days from today, where now's location is, to a
// deadline's day: 0 on the day itself, negative once it is over.
func DaysLeft(deadline, now time.Time) int {
	y, m, d := now.Date()
	return int(Day(deadline).Sub(time.Date(y, m, d, 0, 0, 0, 0, time.UTC)).Hours() / 24)
}
