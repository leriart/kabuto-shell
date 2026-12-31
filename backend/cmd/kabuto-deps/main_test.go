package main

import (
	"testing"
)

func TestDetectFamilyMatchesSupportedAliases(t *testing.T) {
	cases := []struct {
		id     string
		idLike string
		want   string
	}{
		{"debian", "", "debian"},
		{"ubuntu", "debian", "debian"},
		{"elementary", "ubuntu", "debian"},
		{"kali", "debian", "debian"},
		{"raspbian", "debian", "debian"},
		{"deepin", "debian", "debian"},
		{"mx", "debian", "debian"},
		{"parrot", "debian", "debian"},
		{"artix", "arch", "arch"},
		{"archlinux", "", "arch"},
		{"rebornos", "arch", "arch"},
		{"rocky", "rhel", "fedora"},
		{"almalinux", "fedora", "fedora"},
		{"ultramarine", "fedora", "fedora"},
		{"opensuse-tumbleweed", "opensuse suse", "opensuse"},
		{"steamos", "arch", "steamos"},
		{"bazzite", "fedora", "bazzite"},
		{"nixos", "", "nixos"},
		{"desconocida", "", "unknown"},
	}
	for _, tc := range cases {
		got := detectFamily(map[string]string{
			"ID":      tc.id,
			"ID_LIKE": tc.idLike,
		}, false)
		if got != tc.want {
			t.Fatalf("detectFamily(ID=%q, ID_LIKE=%q) = %q, quiero %q",
				tc.id, tc.idLike, got, tc.want)
		}
	}
}
