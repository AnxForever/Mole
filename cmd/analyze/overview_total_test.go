package main

import (
	"path/filepath"
	"testing"
)

func TestRefreshOverviewTotalCountsNestedRowsOnce(t *testing.T) {
	home := filepath.Join(string(filepath.Separator), "fixture", "Users", "me")
	t.Setenv("USERPROFILE", home)
	drive := filepath.Join(string(filepath.Separator), "fixture")
	appData := filepath.Join(home, "AppData")
	rows := []dirEntry{
		{Name: "Home", Path: home, IsDir: true, Size: 300},
		{Name: "User AppData", Path: appData, IsDir: true, Size: 200},
		{Name: "npm Cache", Path: filepath.Join(appData, "Local", "npm-cache"), IsDir: true, Size: 50},
		{Name: "Old Downloads (90d+)", Path: filepath.Join(home, "Downloads"), IsDir: true, Size: 40},
		{Name: "Local Disk", Path: drive, IsDir: true, Size: 1000},
	}

	m := model{entries: rows}
	m.refreshOverviewTotal()
	if m.totalSize != 1000 {
		t.Fatalf("the drive already holds every folder row, want 1000, got %d", m.totalSize)
	}

	m.entries = rows[:4]
	m.refreshOverviewTotal()
	if m.totalSize != 500 {
		t.Fatalf("Home plus AppData, want 500, got %d", m.totalSize)
	}

	m.entries = rows
	m.entries[4].Size = 0
	m.refreshOverviewTotal()
	if m.totalSize != 500 {
		t.Fatalf("rows on an unmeasured drive still count, want 500, got %d", m.totalSize)
	}
}
