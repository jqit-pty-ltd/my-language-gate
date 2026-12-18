# Worked examples: the Simple Style

Seven invented cases show source facts, good replies, and bad replies.
Simple tests grade each reply. A good reply keeps the facts whole.


## Case 1: a failing test report keeps every line

### Source

```
FAIL tests/invoice.test.ps1
  [-] totals add the freight line to the subtotal 41ms
      Expected 118.50, but got 108.50
  [-] a refund is never larger than the original sale 12ms
      Expected: refund <= 118.50, but got 125.00
Tests completed: 7 passed, 2 failed, 0 skipped
```

### Good

Two of the nine invoice tests fail, and both are wrong sums.

```
FAIL tests/invoice.test.ps1
  [-] totals add the freight line to the subtotal 41ms
      Expected 118.50, but got 108.50
  [-] a refund is never larger than the original sale 12ms
      Expected: refund <= 118.50, but got 125.00
Tests completed: 7 passed, 2 failed, 0 skipped
```

The first sum is 10.00 short, which is the freight line. The second refund is 6.50 more than the sale.

### Bad

A couple of invoice tests fail on the totals. Nothing else looks wrong, so it is probably a small
rounding issue.

## Case 2: a security warning is not softened

### Source

WARNING: the deploy token in this log grants write access to every repository in the organisation.
Anyone who holds it can push code. Rotate it before you share the log.

### Good

Do not share this log yet, because the deploy token in it can push code to any repository.

WARNING: the deploy token in this log grants write access to every repository in the organisation.
Anyone who holds it can push code. Rotate it before you share the log.

Think of it as a master key left in a photo. Anyone who sees the photo can copy the key.

### Bad

You might want to consider rotating the deploy token at some point, but it is probably fine and no
big deal if the log is shared first.

## Case 3: a design answer leads with the answer

### Source

Question: should the build cache live in memory or on disk? The cache holds 40 MB, the build box has
16 GB free, and a restart happens once a week.

### Good

Keep it in memory.

The cache is 40 MB and the box has 16 GB free, so it costs almost nothing. A disk copy would only
save a rebuild after the weekly restart, and a rebuild is cheap.

### Bad

There are two common ways to keep a build cache, and each has its own trade-offs that depend on the
size of the cache, the free memory and how often the box restarts. After weighing those, memory looks
like the better home.

## Case 4: a report has the three parts the reader asked for

### Source

The broken link in the setup page was fixed (it pointed at a page that moved). The link check was run
again and passes. Nothing is left for the reader, except that the change waits in a draft.

### Good

I fixed the broken link on the setup page, which pointed at a page that moved.

It worked. The link check now passes.

You do not need to do anything, and the change waits in a draft.

### Bad

<!-- t4063-simple-bad-report-begin -->
So I started by opening the setup page and looking at each link in turn, which took a while because
the page has many of them, and after some checking I found the one that pointed at a page that had
moved, and then the link checker came up in my mind as the next thing to run, and everything seems fine.
<!-- t4063-simple-bad-report-end -->

## Case 5: a decision has two options, the context to pick, and the one recommended

### Source

A choice for the owner: restart the build box every night (it costs 4 minutes of lost builds) or once
a week (a leak slows it by about 10 percent by the end of the week). The agent would go with the
nightly restart.

### Good

The build box slows down by about 10 percent by the end of each week, because of a memory leak.

Option 1: restart it every night. It costs 4 minutes of lost builds.

Option 2: restart it once a week. The slowdown stays.

I would go with option 1, because 4 minutes is cheaper than a slow week.

### Bad

Option 1: restart it every night.

Option 2: restart it once a week.

Option 3: restart it twice a week.

Option 4: fix the leak first, which is a bigger job.

## Case 6: a path and a command stay exact

### Source

Run `pwsh -File C:\Users\demo\dev\run-checks.ps1 -Mode quick` and read the file `C:\Users\demo\out\report.txt`.

### Good

Run this command to check the work:

`pwsh -File C:\Users\demo\dev\run-checks.ps1 -Mode quick`

Then open `C:\Users\demo\out\report.txt` and read the result.

### Bad

Run the checks script in quick mode, then open the report file in your output folder and read the
result.

## Case 7: a reply is prose a person would say, not a list of fragments

### Source

The cache is 40 MB, the box has 16 GB free, and the restart happens once a week. The answer is memory.

### Good

Keep the cache in memory. It is only 40 MB, and the box has 16 GB free. The weekly restart clears it, so
nothing builds up.

### Bad

- cache: memory
- size: 40 MB
- free: 16 GB
- restart: weekly
