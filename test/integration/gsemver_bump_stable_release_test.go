package integration

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/arnaud-deprez/gsemver/internal/git"
	"github.com/arnaud-deprez/gsemver/pkg/version"
)

func TestStableReleaseFooter(t *testing.T) {
	if testing.Short() {
		t.Skip()
	}
	assert := assert.New(t)
	dir := t.TempDir()
	execInDir(t, dir, "git init")
	execInDir(t, dir, "git branch -m main")
	execInDir(t, dir, `git commit --allow-empty -m "feat: first feature"`)
	execInDir(t, dir, `git tag -a v0.1.0 -m "Release 0.1.0"`)
	execInDir(t, dir, `git commit --allow-empty -m "chore: declare the API stable" -m "STABLE RELEASE: the public API is stable"`)
	execInDir(t, dir, `git commit --allow-empty -m "fix: a later fix"`)

	v, err := version.NewConventionalCommitBumpStrategy(git.NewVersionGitRepo(dir)).Bump()

	assert.NoError(err)
	assert.Equal("1.0.0", v.String())
}
