// Rewrites the pinned "Tufts team status" issue from milestones, issues and pull requests.
// Run by .github/workflows/team-status.yaml through actions/github-script.

const TITLE = 'Tufts team status';
const GUIDE = 'https://claude.ai/artifact/3tgK1rFygxLegfH6qs6VK7';
const STALE_DAYS = 3;
const DAY = 86400000;

module.exports = async ({ github, context }) => {
  const { owner, repo } = context.repo;
  const now = new Date();
  const lookbackDays = now.getUTCDay() === 1 ? 3 : 1;
  const since = new Date(now.getTime() - lookbackDays * DAY);

  const issues = await github.paginate(github.rest.issues.listForRepo, { owner, repo, state: 'all', per_page: 100 });
  const openIssues = issues.filter((i) => !i.pull_request && i.state === 'open' && i.title !== TITLE);
  const milestones = await github.paginate(github.rest.issues.listMilestones, { owner, repo, state: 'open', sort: 'due_on', per_page: 100 });
  const pulls = await github.paginate(github.rest.pulls.list, { owner, repo, state: 'all', sort: 'updated', direction: 'desc', per_page: 100 });

  const ref = (i) => `#${i.number}`;
  const short = (text, max = 60) => (text.length > max ? `${text.slice(0, max - 1).trimEnd()}…` : text);
  const owners = (i) => i.assignees.map((a) => a.login);
  const hasLabel = (i, name) => i.labels.some((l) => l.name === name);
  const daysAgo = (iso) => Math.floor((now.getTime() - new Date(iso).getTime()) / DAY);
  const day = (iso) => new Date(iso).toLocaleDateString('en-US', { timeZone: 'America/Los_Angeles', month: 'short', day: 'numeric' });
  // GitHub stores a milestone's due date as midnight UTC on that date; it is due through the end of that day.
  const dueDay = (m) => new Date(m.due_on).toLocaleDateString('en-US', { timeZone: 'UTC', month: 'short', day: 'numeric' });
  const pastDue = (m) => new Date(m.due_on).getTime() + DAY <= now.getTime();

  // Pull requests linked to each issue: "Closes #N", "Fixes #N" or "Refs #N" (or the owner/repo#N form) in the PR body.
  // A bare "#N" mentioned for context does not count.
  const linked = new Map();
  const issueRef = new RegExp(`\\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|refs?)\\b:?\\s+(?:${owner}/${repo})?#(\\d+)\\b`, 'gi');
  for (const p of pulls) {
    const numbers = new Set([...(p.body || '').matchAll(issueRef)].map((m) => Number(m[1])));
    for (const n of numbers) linked.set(n, [...(linked.get(n) || []), p]);
  }

  // Where a ticket stands, from its linked pull requests.
  const stateOf = (i) => {
    const prs = linked.get(i.number) || [];
    const open = prs.filter((p) => p.state === 'open');
    const review = open.find((p) => !p.draft);
    if (review) return { label: `in review (${ref(review)})`, working: true };
    if (open.length) return { label: `in progress (${ref(open[0])} draft)`, working: true };
    if (hasLabel(i, 'Blocked')) return { label: 'blocked', working: false };
    const merged = prs.find((p) => p.merged_at);
    if (merged) return { label: `part merged (${ref(merged)}), ticket still open`, working: false };
    return { label: 'to do', working: false };
  };
  const lastActivity = (i) => Math.max(new Date(i.updated_at).getTime(), ...(linked.get(i.number) || []).map((p) => new Date(p.updated_at).getTime()));

  // Overdue milestones, the one due next, and the one after it.
  const overdue = milestones.filter((m) => m.due_on && pastDue(m) && m.open_issues > 0);
  const upcoming = milestones.filter((m) => m.due_on && !pastDue(m)).slice(0, 2);
  const focus = [...overdue, ...upcoming];
  const focusNumbers = new Set(focus.map((m) => m.number));
  const inFocus = openIssues.filter((i) => i.milestone && focusNumbers.has(i.milestone.number));

  const lines = [
    `Updated ${now.toLocaleString('en-US', { timeZone: 'America/Los_Angeles', weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })} PT, every weekday. Edits here are overwritten; comment on the tickets instead. Context and what to pick up when stuck: [Tufts team guide](${GUIDE}).`,
    '',
    focus.map((m) => {
      const total = m.open_issues + m.closed_issues;
      const left = Math.ceil((new Date(m.due_on).getTime() + DAY - now.getTime()) / DAY);
      const when = pastDue(m) ? `**overdue**, was due ${dueDay(m)}` : `due ${dueDay(m)}, ${left} day${left === 1 ? '' : 's'} left`;
      return `**[${m.title}](${m.html_url})** ${when}: ${m.closed_issues} of ${total} closed`;
    }).join('<br>'),
    '',
  ];

  // Needs action: reviews waiting, work gone quiet, tickets with no owner.
  const action = [];
  for (const p of pulls.filter((pr) => pr.state === 'open' && !pr.draft)) {
    const reviewers = [...p.requested_reviewers.map((r) => r.login), ...(p.requested_teams || []).map((t) => t.slug)];
    const who = reviewers.length ? `review requested from ${reviewers.join(', ')}` : '**no reviewer requested**';
    action.push(`- **Review** ${ref(p)} ${short(p.title)} by ${p.user.login}: open ${daysAgo(p.created_at)} days, ${who}`);
  }
  for (const i of inFocus) {
    const quiet = daysAgo(new Date(lastActivity(i)).toISOString());
    if (stateOf(i).working && quiet >= STALE_DAYS) {
      action.push(`- **Quiet** ${ref(i)} ${short(i.title)} (${owners(i).join(', ') || 'nobody'}): no activity for ${quiet} days`);
    }
  }
  for (const i of inFocus.filter((t) => !t.assignees.length)) {
    action.push(`- **No owner** ${ref(i)} ${short(i.title)} (${i.milestone.title})`);
  }
  lines.push('## Needs action', '', action.length ? action.join('\n') : 'Nothing waiting.', '');

  // Each person's tickets in those milestones, working ones first.
  const people = [...new Set(inFocus.flatMap(owners))].sort();
  lines.push('## By person', '');
  for (const person of people) {
    const mine = inFocus
      .filter((i) => owners(i).includes(person))
      .sort((a, b) => Number(stateOf(b).working) - Number(stateOf(a).working) || new Date(a.milestone.due_on) - new Date(b.milestone.due_on));
    lines.push(`**${person}**`, ...mine.map((i) => `- ${ref(i)} ${short(i.title)} · ${i.milestone.title} · ${stateOf(i).label}`), '');
  }

  // Blocked tickets in those milestones, with what their latest comment says.
  const blocked = openIssues.filter((i) => hasLabel(i, 'Blocked'));
  const blockedNow = blocked.filter((i) => inFocus.includes(i));
  lines.push(`## Blocked in these milestones (${blockedNow.length})`, '');
  for (const i of blockedNow) {
    const comments = await github.paginate(github.rest.issues.listComments, { owner, repo, issue_number: i.number, per_page: 100 });
    const last = comments[comments.length - 1];
    const said = last
      ? `: "${short(last.body.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/@(\w)/g, '$1').replace(/\s+/g, ' ').trim(), 140)}" (${last.user.login}, ${day(last.created_at)})`
      : '';
    lines.push(`- ${ref(i)} ${short(i.title)} (${owners(i).join(', ') || 'nobody'})${said}`);
  }
  if (!blockedNow.length) lines.push('Nothing.');
  const later = blocked.length - blockedNow.length;
  if (later > 0) {
    const query = encodeURIComponent('is:issue is:open label:Blocked');
    lines.push('', `${later} more blocked tickets in later milestones: [list](https://github.com/${owner}/${repo}/issues?q=${query}).`);
  }
  lines.push('');

  const closed = issues.filter((i) => !i.pull_request && i.closed_at && new Date(i.closed_at) >= since);
  const merged = pulls.filter((p) => p.merged_at && new Date(p.merged_at) >= since);
  const done = [...closed.map((i) => `- Closed ${ref(i)} ${i.title}`), ...merged.map((p) => `- Merged ${ref(p)} ${p.title}`)];
  lines.push(`<details><summary>Done since ${day(since.toISOString())} (${done.length})</summary>`, '', done.length ? done.join('\n') : 'Nothing closed or merged.', '', '</details>');

  const body = lines.join('\n');
  const existing = issues.find((i) => !i.pull_request && i.state === 'open' && i.title === TITLE);
  if (existing) {
    await github.rest.issues.update({ owner, repo, issue_number: existing.number, body });
  } else {
    await github.rest.issues.create({ owner, repo, title: TITLE, body, labels: ['Tufts', 'Documentation'] });
  }
};
