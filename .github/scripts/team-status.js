// Rewrites the pinned "Tufts team status" issue from milestones, issues and pull requests.
// Run by .github/workflows/team-status.yaml through actions/github-script.

const TITLE = 'Tufts team status';
const GUIDE = 'https://claude.ai/artifact/3tgK1rFygxLegfH6qs6VK7';
const FLAGS = ['Blocked', 'High Priority', 'Needs Discussion'];

module.exports = async ({ github, context }) => {
  const { owner, repo } = context.repo;
  const now = new Date();
  const lookbackDays = now.getUTCDay() === 1 ? 3 : 1;
  const since = new Date(now.getTime() - lookbackDays * 86400000);

  const issues = await github.paginate(github.rest.issues.listForRepo, { owner, repo, state: 'all', per_page: 100 });
  const openIssues = issues.filter((i) => !i.pull_request && i.state === 'open');
  const milestones = await github.paginate(github.rest.issues.listMilestones, { owner, repo, state: 'open', sort: 'due_on', per_page: 100 });
  const pulls = await github.paginate(github.rest.pulls.list, { owner, repo, state: 'all', sort: 'updated', direction: 'desc', per_page: 100 });

  const ref = (i) => `#${i.number}`;
  const owners = (i) => i.assignees.map((a) => a.login).join(', ') || 'nobody';
  const flags = (i) => i.labels.map((l) => l.name).filter((n) => FLAGS.includes(n)).join(', ');
  const day = (iso) => new Date(iso).toLocaleDateString('en-US', { timeZone: 'America/Los_Angeles', month: 'short', day: 'numeric' });
  // GitHub stores a milestone's due date as midnight UTC on that date; it is due through the end of that day.
  const dueDay = (m) => new Date(m.due_on).toLocaleDateString('en-US', { timeZone: 'UTC', month: 'short', day: 'numeric' });
  const pastDue = (m) => new Date(m.due_on).getTime() + 86400000 <= now.getTime();
  const row = (i) => `| ${ref(i)} ${i.title} | ${owners(i)} | ${flags(i)} |`;

  const lines = [
    `Updated ${now.toLocaleString('en-US', { timeZone: 'America/Los_Angeles', weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })} PT by the Team status workflow, every weekday morning. Edits here are overwritten; comment on the tickets instead.`,
    '',
    `How we work, the timeline and what to pick up when stuck: [Tufts team guide](${GUIDE}).`,
    '',
  ];

  // Overdue milestones plus the next two that are due.
  const upcoming = milestones.filter((m) => m.due_on && !pastDue(m)).slice(0, 2);
  const overdue = milestones.filter((m) => m.due_on && pastDue(m) && m.open_issues > 0);
  for (const m of [...overdue, ...upcoming]) {
    const total = m.open_issues + m.closed_issues;
    const late = pastDue(m) ? ', overdue' : '';
    lines.push(`## [${m.title}](${m.html_url}) (due ${dueDay(m)}${late}): ${m.closed_issues} of ${total} closed`, '');
    const open = openIssues.filter((i) => i.milestone && i.milestone.number === m.number);
    if (open.length) {
      lines.push('| Ticket | Owner | Flags |', '| --- | --- | --- |', ...open.map(row), '');
    }
  }

  const blocked = openIssues.filter((i) => i.labels.some((l) => l.name === 'Blocked'));
  lines.push(`## Blocked (${blocked.length})`, '');
  if (blocked.length) {
    lines.push('<details><summary>Show the blocked tickets</summary>', '', '| Ticket | Owner | Flags |', '| --- | --- | --- |', ...blocked.map(row), '', '</details>', '');
  } else {
    lines.push('Nothing is blocked.', '');
  }

  const openPulls = pulls.filter((p) => p.state === 'open');
  lines.push(`## Open pull requests (${openPulls.length})`, '');
  if (openPulls.length) {
    lines.push('| Pull request | Author | State |', '| --- | --- | --- |');
    for (const p of openPulls) {
      lines.push(`| ${ref(p)} ${p.title} | ${p.user.login} | ${p.draft ? 'draft' : 'ready for review'} |`);
    }
    lines.push('');
  }

  const closed = issues.filter((i) => !i.pull_request && i.closed_at && new Date(i.closed_at) >= since);
  const merged = pulls.filter((p) => p.merged_at && new Date(p.merged_at) >= since);
  lines.push(`## Done since ${day(since.toISOString())}`, '');
  const done = [...closed.map((i) => `- Closed ${ref(i)} ${i.title}`), ...merged.map((p) => `- Merged ${ref(p)} ${p.title}`)];
  lines.push(done.length ? done.join('\n') : 'Nothing closed or merged.', '');

  const body = lines.join('\n');
  const existing = openIssues.find((i) => i.title === TITLE);
  if (existing) {
    await github.rest.issues.update({ owner, repo, issue_number: existing.number, body });
  } else {
    await github.rest.issues.create({ owner, repo, title: TITLE, body, labels: ['Tufts', 'Documentation'] });
  }
};
