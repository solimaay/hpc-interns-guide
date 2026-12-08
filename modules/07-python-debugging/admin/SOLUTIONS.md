# Python debugging answer key

> **Spoilers.** This file names the cause and the fix of every exercise in `inject-pybug.sh`. Interns should try the exercise first: `--hint`, then `sudo bash inject-pybug.sh --reveal` (same content as below).
>
> The exercises are readable in the script on every node, so treat them as practice, not an assessment. The check also runs the intern's program on a second data set, so hard-coding the output fails.

All exercises are planted with `sudo` and fixed **without** `sudo`. The work area is `~/py-lab/<name>/`.

## Overview

| Exercise | Chapter | Program | Topic |
|---|---|---|---|
| `scaling-pdb` | 2 | `scaling.py` | debugging with pdb |
| `leftover-breakpoint` | 2 | `job_stats.py` | programs in batch jobs |
| `job-no-env` | 2 | `run.sh` | virtual environments in job scripts |
| `shadowed-module` | 3 | `scores.py` | imports and file names |
| `string-math` | 3 | `add_pairs.py` | data types |
| `slice-off-by-one` | 3 | `report.py` | indexing and slicing |
| `list-alias` | 3 | `scale.py` | lists are shared, not copied |
| `no-return` | 3 | `convert.py` | functions and return values |
| `mutable-default` | 3 | `queue_report.py` | function arguments |
| `builtin-shadow` | 3 | `runtimes.py` | names and built-ins |
| `dict-keyerror` | 3 | `wordcount.py` | dictionaries |
| `indent-syntax` | 3 | `classify.py` | syntax and indentation |
| `traceback-read` | 4 | `main.py` | reading a traceback |
| `cwd-path` | 4 | `summarize.py` | where a program runs from |
| `log-overwrite` | 4 | `track.py` | file modes |
| `file-perms` | 4 | `report.py` | files and permissions |
| `encoding-bom` | 4 | `scores.py` | text encodings |
| `with-close` | 4 | `export.py` | closing files |
| `exc-swallow` | 4 | `failures.py` | exception handling |
| `csv-delim` | 5 | `grades.py` | the csv module |

## Chapter 2: Python tools and environment

### `scaling-pdb`

**Ticket:** My scaling study (/home/USER/py-lab/scaling-pdb/scaling.py) prints a parallel-efficiency table, but the efficiency is far above 1.0 for 8 and 16 cores, which cannot be right (efficiency = speedup / cores, never more than about 1). Find the bug using the debugger (python3 -m pdb scaling.py, with 'n', 'p variable', 'c') and fix it.

**Hint:** Stop inside the loop and print speedup and efficiency for one row, then do the arithmetic by hand. Which of the two formulas gives a different number than you expect?

**Answer:**

```text
Cause: efficiency was computed with '*' instead of '/'. Speedup is T1 / Tp and efficiency is speedup / cores.
Fix:   in scaling.py
         change:
           efficiency = speedup * cores
         into:
           efficiency = speedup / cores
```

### `leftover-breakpoint`

**Ticket:** My job script runs python3 job_stats.py (/home/USER/py-lab/leftover-breakpoint) inside a Slurm batch job. Interactively the program stops at a '(Pdb)' prompt; in the batch job it dies with 'bdb.BdbQuit' and no result, because there is nobody to type at the prompt. Fix the program so it runs by itself and prints the summary.

**Hint:** Somebody was debugging and left a call in the code that opens the debugger. grep -n breakpoint job_stats.py

**Answer:**

```text
Cause: A forgotten breakpoint() call. A batch job has no terminal, so the debugger cannot be answered: remove debugging calls before submitting.
Fix:   in job_stats.py
         change:
           breakpoint()   # debugging, remember to remove
           mean = total / len(times)
         into:
           mean = total / len(times)
```

### `job-no-env`

**Ticket:** My job script /home/USER/py-lab/job-no-env/run.sh fails with "ModuleNotFoundError: No module named 'labstats'". The same program works when I activate the project's virtual environment (.venv) by hand first and then run it, but a job script starts with a clean shell. Fix run.sh so the job works. Test it the way Slurm would: bash run.sh (from any folder).

**Hint:** Look at what is inside .venv/bin. A job script has to do by itself everything you do by hand before running the program.

**Answer:**

```text
Cause: run.sh never activated the virtual environment, so python3 was the system Python without the labstats package.
Fix:   In run.sh, before the python3 line, add:  source .venv/bin/activate   (or call .venv/bin/python3 analyze.py directly). Keep the cd to the script's own folder.
```

## Chapter 3: Python basics and data handling

### `shadowed-module`

**Ticket:** scores.py (/home/USER/py-lab/shadowed-module) reads scores.csv with the standard 'csv' module. It worked yesterday, today it stops with "AttributeError: module 'csv' has no attribute 'reader'", though I changed nothing in scores.py. Python's own csv module has a reader. Fix it without changing what scores.py prints.

**Hint:** Python looks for 'import csv' first in the program's own folder. What else is in this folder? (ls)

**Answer:**

```text
Cause: A file called csv.py in the same folder hides Python's standard csv module. Never name your own files after standard modules (csv, random, json, os ...).
Fix:   Rename the helper file csv.py to something else (mv csv.py csv_helpers.py), and remove the stale cache: rm -r __pycache__
```

### `string-math`

**Ticket:** add_pairs.py (/home/USER/py-lab/string-math) should add the two numbers on each line of pairs.txt, but 10 + 5 prints 105, not 15. No error message, just wrong answers. Fix it.

**Hint:** print(type(a)). What does line.split() give you: numbers or text? And what does + do to two pieces of text?

**Answer:**

```text
Cause: Text read from a file is a string; + on two strings joins them. Convert with int() (or float()) before doing arithmetic.
Fix:   in add_pairs.py
         change:
           a, b = line.split()
         into:
           a, b = (int(x) for x in line.split())
```

### `slice-off-by-one`

**Ticket:** report.py (/home/USER/py-lab/slice-off-by-one) prints the first 3 and the last 5 results from results.txt, but it shows only 2 values for 'first 3' and the 'last 5' list is missing the final result, so the mean is wrong. Fix both.

**Hint:** A slice a[start:stop] includes start and EXCLUDES stop. Counting starts at 0. Try the slices by hand in python3 with a list of 10 numbers.

**Answer:**

```text
Cause: Two slice boundaries were off by one: [1:3] starts at the second item, and [-5:-1] stops before the last one. Use [:3] and [-5:].
Fix:   in report.py
         change:
           first = results[1:3]
         into:
           first = results[:3]
         change:
           last = results[-5:-1]
         into:
           last = results[-5:]
```

### `list-alias`

**Ticket:** scale.py (/home/USER/py-lab/list-alias) should print the baseline values and a scaled copy (doubled). The scaled list is right, but the baseline list is changed too: both show doubled numbers. The baseline must stay as it was read. Fix it.

**Hint:** After b = a, are there two lists or one list with two names? Check with 'a is b', or change b[0] and print a.

**Answer:**

```text
Cause: scaled = baseline does not copy the list; both names point to the same list. Use baseline.copy() (or list(baseline), or baseline[:]).
Fix:   in scale.py
         change:
           scaled = baseline
         into:
           scaled = baseline.copy()
```

### `no-return`

**Ticket:** convert.py (/home/USER/py-lab/no-return) converts the temperatures in temps.txt from Fahrenheit to Celsius with a function, but stops with: TypeError: unsupported format string passed to NoneType.__format__. The calculation inside the function is correct. Fix it.

**Hint:** 'NoneType' means a value is None. What does a Python function give back when it has no return statement?

**Answer:**

```text
Cause: to_celsius() computed the value but never returned it, so the caller received None. Add 'return'.
Fix:   in convert.py
         change:
               celsius = (f - 32) * 5 / 9
         into:
               return (f - 32) * 5 / 9
```

### `mutable-default`

**Ticket:** queue_report.py (/home/USER/py-lab/mutable-default) prints each user and a list holding ONLY that user's job, one call per line of users.txt. But from the second line on the list also contains the jobs of the earlier users. Each call starts without a list, so this should not happen. Fix it.

**Hint:** Look at the def line. When is a default value like jobs=[] created: on every call, or once when the function is defined? Call the function twice and print the result.

**Answer:**

```text
Cause: A mutable default argument (jobs=[]) is created once and shared by all calls. Use jobs=None and create the list inside the function.
Fix:   in queue_report.py
         change:
           def add_job(job, jobs=[]):
         into:
           def add_job(job, jobs=None):
               if jobs is None:
                   jobs = []
```

### `builtin-shadow`

**Ticket:** runtimes.py (/home/USER/py-lab/builtin-shadow) summarises the run times in runtimes.txt. It stops with "TypeError: 'int' object is not callable" on the line total = sum(values), and sum(values) is perfectly valid Python. Find out why it fails and fix it, keeping the program's output.

**Hint:** The error says something called 'sum' is an int. Search the whole file for the word sum: grep -n sum runtimes.py

**Answer:**

```text
Cause: A variable named sum replaced Python's built-in function sum(). Never reuse names of built-ins (sum, list, max, min, len, input ...) for variables.
Fix:   in runtimes.py
         change:
           sum = 0   # running total
           
           def stats(values):
         into:
           def stats(values):
```

### `dict-keyerror`

**Ticket:** wordcount.py (/home/USER/py-lab/dict-keyerror) counts how often each word appears in words.txt and prints the three most frequent. It dies with a KeyError on the very first word. Fix it so it prints the top 3.

**Hint:** Reading counts[word] for a word you have not stored yet is an error. dict.get(key, default) gives a default instead.

**Answer:**

```text
Cause: counts[word] + 1 fails for a word not yet in the dictionary. Use counts.get(word, 0) + 1 (or collections.Counter).
Fix:   in wordcount.py
         change:
           counts[word] = counts[word] + 1
         into:
           counts[word] = counts.get(word, 0) + 1
```

### `indent-syntax`

**Ticket:** classify.py (/home/USER/py-lab/indent-syntax) labels each run time in durations.txt as short, medium or long, but Python will not even start it: it reports a syntax error. Fix it. After you fix one error a second one may appear: read each message carefully, including the line number and the caret (^).

**Hint:** Python reports the line where it noticed the problem, which can be the line after the real mistake. Check each if/elif/else line, and that blocks are indented consistently.

**Answer:**

```text
Cause: Two classic errors: a missing ':' at the end of the 'if' line (SyntaxError) and a block that is not indented under its 'elif' (IndentationError).
Fix:   in classify.py
         change:
               if seconds < 60
         into:
               if seconds < 60:
         change:
               return "medium"
         into:
                   return "medium"
```

## Chapter 4: File handling, error handling and debugging

### `traceback-read`

**Ticket:** Running 'python3 main.py' in /home/USER/py-lab/traceback-read dies with a long traceback (three of my files are listed). It should print one summary line about the jobs in jobs.log. Read the traceback from the BOTTOM: what is the error, which line caused it, and what in the data triggers it? Fix the program so it prints the summary.

**Hint:** The last line of a traceback names the error; the frame just above it is where it happened; the frames above that are who called it. Open jobs.log and look at the line the program choked on.

**Answer:**

```text
Cause: The data has a comment line and a blank line that parse_line() cannot handle. report.py used to skip them; that check was removed. Lines like these must be skipped before they are parsed.
Fix:   in report.py
         delete:
                       if not line.strip() or line.startswith('#'):
                           continue
           
```

### `cwd-path`

**Ticket:** summarize.py (/home/USER/py-lab/cwd-path) works when I run it from its own folder, but the job script runs it from my home folder with python3 /home/USER/py-lab/cwd-path/summarize.py and it fails with FileNotFoundError. The data file is in the data/ folder next to the program. Make it work from any folder. (Test: cd ~ and run it with the full path.)

**Hint:** A relative path like 'data/readings.txt' is relative to the folder you RUN from, not to the program. Python gives you the program's own location in __file__.

**Answer:**

```text
Cause: The program opened 'data/readings.txt' relative to the current folder. Build the path from the program's location: Path(__file__).resolve().parent / 'data' / 'readings.txt'.
Fix:   in summarize.py
         change:
           Path('data/readings.txt')
         into:
           Path(__file__).resolve().parent / 'data' / 'readings.txt'
```

### `log-overwrite`

**Ticket:** track.py (/home/USER/py-lab/log-overwrite) adds a line to history.log each time it runs and prints how many runs are recorded. history.log already holds earlier runs, but after running the program the count is always 1: the old history is gone. The history must be kept, and the new run added to it. Fix it. (Careful: the program damages history.log each time you run it; that is how you see the bug.)

**Hint:** open(name, mode): which mode adds to the end of a file, and which one empties it first?

**Answer:**

```text
Cause: Mode 'w' truncates the file when it is opened. Use 'a' (append) to add to the end.
Fix:   in track.py
         change:
           open('history.log', 'w')
         into:
           open('history.log', 'a')
```

### `file-perms`

**Ticket:** report.py (/home/USER/py-lab/file-perms) writes out/report.txt from data.txt. Since last night's job it stops with PermissionError: [Errno 13] Permission denied: 'out/report.txt'. The program is fine and you own the folder. Make 'python3 report.py' work again, as your normal user (no sudo).

**Hint:** ls -l out/ : who owns report.txt? And who owns the folder out/ itself? What may the owner of a folder do with the files inside it?

**Answer:**

```text
Cause: A job run as root left out/report.txt owned by root, so the normal user may not overwrite it.
Fix:   ls -l out/ shows report.txt owned by root. You cannot chmod it, but you own the folder, so you may delete or rename the file: rm out/report.txt (then run python3 report.py).
```

### `encoding-bom`

**Ticket:** scores.py (/home/USER/py-lab/encoding-bom) reads students.csv (exported from Excel) with csv.DictReader and prints the number of students and the best one. It stops with KeyError: 'name', but the header line clearly says name,score when I open the file. Fix the program (not by editing the data file: new exports will look the same).

**Hint:** print(rows[0].keys()) and look closely at the first key; or: head -c 20 students.csv | od -c . Some programs put an invisible mark at the start of a UTF-8 file.

**Answer:**

```text
Cause: Excel writes a byte-order mark (BOM) at the start of the file; read as plain UTF-8 it becomes an invisible character glued to the first header, so the key is '\ufeffname'. Open with encoding='utf-8-sig'.
Fix:   in scores.py
         delete:
           , encoding='utf-8-sig'
```

### `with-close`

**Ticket:** export.py (/home/USER/py-lab/with-close) writes the squares of the numbers in numbers.txt to results.txt and then reads the file back to report how many lines it wrote. It always says 'lines written: 0', yet when the program has ended results.txt is full. Fix it so the count is right.

**Hint:** Python buffers writes and only pushes them to the file when it is closed (or flushed). When is f closed in this program? Chapter 4 shows a form of open that closes the file for you.

**Answer:**

```text
Cause: The file was never closed before it was read back, so the written data was still in the buffer. Use 'with open(...) as f:' (or f.close()).
Fix:   in export.py
         change:
           f = open('results.txt', 'w')
           for v in values:
               print(v * v, file=f)
         into:
           with open('results.txt', 'w') as f:
               for v in values:
                   print(v * v, file=f)
```

### `exc-swallow`

**Ticket:** failures.py (/home/USER/py-lab/exc-swallow) counts the FAILED jobs in jobs.txt. It reports 'failed jobs: 1', but I can see more FAILED lines in the file (grep -c FAILED jobs.txt). The program never shows an error. Find out why the count is wrong and fix it.

**Hint:** A bare 'except: pass' hides every error. Remove the try/except temporarily and run again: what error appears, and on which line of the data?

**Answer:**

```text
Cause: A bare 'except' ended the loop silently at the first blank line (IndexError), so the later lines were never counted. Handle the expected case (skip blank lines) and do not swallow all errors.
Fix:   Remove 'try/except: pass'. Run it: IndexError on the blank line. Skip lines with fewer than 2 fields (if len(parts) < 2: continue) inside the loop, and count the rest.
```

## Chapter 5: Introduction to libraries

### `csv-delim`

**Ticket:** grades.py (/home/USER/py-lab/csv-delim) prints the average grade per course from grades.csv (columns: name, course, grade). It stops with KeyError: 'course'. The file opens fine in a spreadsheet. Fix the program.

**Hint:** Look at the raw file with 'head grades.csv'. What character separates the columns? What does csv.DictReader assume by default?

**Answer:**

```text
Cause: The file is separated by semicolons (a common export from European spreadsheets); csv assumes commas, so each line was one big column. Pass delimiter=';'.
Fix:   in grades.py
         change:
           csv.DictReader(f)
         into:
           csv.DictReader(f, delimiter=';')
```

