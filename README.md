# FTSK - GUI

![FTSK Logo](./media/FTSK_icon.svg)

`FTSK - Fast Task` is Free and Open-Source Software (FOSS) that lets you manage your tasks efficiently. It is fast, lightweight, clutter-free, versatile, and powered by `Fortran`. Tasks are stored as simple `.json` files using [json-fortran](https://github.com/jacobwilliams/json-fortran). This version (`ftsk-gui`) comes with a Graphical User Interface (GUI) built with [qt-fortran](https://github.com/jacobwilliams/qt-fortran) (Qt 6). Installing this package will automatically install the underlying task manager engine`ftsk`. 


## <span style="color:#734f96">Task Cards</span>

In several of the tabs, described below, tasks are listed as cards or rows with a **tick box** on the left. Ticking it finishes the task and moves it to the archive. Finishing a repeating task will create the next in the cycle. In the archive the boxes are ticked and cannot be changed. Archived tasks can only be deleted. The tasks are read again and updated whenever a tab is opened, so tasks changed outside the software (e.g., by editing the files or creating a new task with the command line `ftsk`) will show up.


## <span style="color:#734f96">Window Tabs</span>

### Dashboard 

The dashboard shows a title with the counts of open, overdue and due-today tasks, then two columns and a field below:

- Left: OVERDUE, DUE TODAY and UPCOMING (THIS WEEK), the five tasks due in the next seven days with the highest score and how many more there are. 
- Right: OTHER, the tasks with no due date or due later than this week, the five with the highest score and how many more there are.
- Below: A prompt line to add a task quickly, using `FTSK` task line construction rules (see "CHEAT SHEET" in the Info tab).

Each task is a card showing dots first. The number of dots (1-3) represent the scope of the task while the colour of the dots represent the priority (red = 1/high, yellow=2/medium, grey=3/low). Then, the cards show the task name and the due date in brackets.

![The FTSK-GUI Dashboard](media/gui_dashboard.png)


### Tasks 

There are three sections: TASK LIST, TASK DETAILS and ADD OR MODIFY TASK:

- TASK LIST: The list has column headings PR/SC (priority and scope), TASK (task name), DUE (due date), TIM (due time), PROG (progress), RE (repeat), TAG (tag). (In the archive, they have the headings FINISHED (the date the task was completed) and TAG). At the top, you can switch views between **Active** / **Archive** tasks, **Sort** the list (by `due`, `pr`, `tag`, or `score`) and filter lists (empty or `none` clears the filter). For details on accepted filters, please see the `FTSK` documentation. 
- TASK DETAILS: When a task card is selected, the details of the selected task show up here. These are the details as stored in the file on your computer.
- ADD OR MODIFY TASK: The line is **New task:** (button **Add**, or Enter) when nothing is selected, and **Modify task:** (button **Save**, or Enter) with the line of the selected task when a task is selected; **Delete** deletes the selected task after a question, and **New** (set apart at the end) goes back to a new task. In the archive the edit bar is replaced by **Delete** and **Clear archive**. The coloured **Add field** buttons (priority, scope, due, time, progress, tag, repeat, note; each shows the accepted values) add the short form (`pr:` `sc:` `due:` `tim:` `prog:` `tag:` `re:` `note:`) to the task line above.

![The FTSK-GUI Dashboard](media/gui_tasks.png)


### Calendar 

This tab has a 2 column layout with the CALENDAR and TASK DETAILS on the left, and DAY VIEW on the right:

- CALENDAR: This shows the month as a grid, days with open tasks are bold yellow, today's date is framed, and the selected date is highlighted. `<`, `>` lets you move through the month and **Today** jumpts to today's date.
- TASK DETAILS: This is the same field as in the tasks tab. It shows the details of the currently selected task.
- DAY VIEW: The column shows the open tasks of the selected day as cards in a day view of 2 hour slots (00:00 at the top, 24:00 at the bottom). Tasks without a time of day are in the "all day" slot at the top. Tasks are sorted by time, based on the time (HHMM) attribute. The task cards are identical to those shows on teh dashboard. They are selectable and can be finished by ticking the box left of the card.. 

![The FTSK-GUI Dashboard](media/gui_calendar.png)


### Config 

The configuration tab lets you set the **User Directory** (a full path; existing task files are not moved). **Theme** lets you select a colour theme. This changes the colours of the task text (priority, overdue, due dates, field names, dim text) and the headings. The first entry, "System Colours", simply uses your system's theme for the entire interface. The themes are stored in `palettes.json`, the same as in `ftsk` and `ftsk-tui`. The choice of themes is saved in `config.json`, so all three use it. 

![The FTSK-GUI Dashboard](media/gui_config.png)

The windows below demonstrate two example themes: `ftsk-pastels-light` (left) and `ftsk-petrol` (right).

![The FTSK-GUI Dashboard](media/gui_themes.png)


### Info 

ABOUT FTSK: This displays some general information about the software.
CHEAT SHEET: This is a "cheat sheet" of the keywords for a task line (keyword, short form, meaning, possible values). 

![The FTSK-GUI Dashboard](media/gui_info.png)


## <span style="color:#734f96">Filters and Sorting</span>

The following work as filters and for sorting:

| Instruction | Effect |
|---|---|
| `tag:[word]` (`+[word]`) | only tasks with that tag (`word`) |
| `pr:N` (`:N`) | only tasks that priority (N=1-3); `pr:0` = none set |
| `overdue` | only overdue tasks |
| `due:[date]` (`@[date]`) | tasks due on exactly that day (see `dates` section for an overview of valid dates) |
| `due:FROM..TO` | tasks with due date in the specified range `FROM` and `TO` are dates (e.g., `due:today..+3d`) |
| `re:any`, `re:none`, `re:Np` | only repeating tasks, only tasks that do not repeat, or only those with that specified repeat peior (Np) |
| `sort:due` (default) | overdue first, then by date, undated last; ties by priority |
| `sort:pr` | priority 1 first, none last; ties by due date |
| `sort:tag` | by first tag A-Z, untagged last |
| `sort:score` | what deserves attention now (see `score` section for full explanation) |
| any other word | must occur in the name or note |


## <span style="color:#734f96">Good-to-Know's</span>

### Dates

The following are valid entries for dates:

- An iso date in the format YYYY-MM-DD (e.g., `2026-12-31`).
- `today`, `tomorrow`, `yesterday`, and `none`.
- A weekday (`fri`, `friday`, `thu` ...) weekday always means the **next** such day, never today; e.g., on a Friday, `due:fri` is a week away. 
- A specified time period from today written as +Np or -Np, where N is the number and p is the period. E.g., `-3d`, `+2w`, `+1m`, `+1y`. `+1d` is the same as `tomorrow`, `-1d` is the same as `yesterday`. Valid periods are `d`(days), `w`(weeks), `m`(months), and `y`(years). 


**Note**:
The current date ("today") is always read from the clock each time `ftsk` runs. 


### Score

For each task, a `score` is calculated. It is higher for high priority, large scope scope and an approaching due date. Making progress on a large task reduces its score. The score can be used for ranking tasks using `sort:score`.

**Details.** `sort:score` ranks by priority first (20 points per level: 60, 40, 20; 1 = highest, 3 = lowest), then the due date (overdue 100+, today 60, within 3 days 40, within a week 20), with a small bonus for tasks that are already started. **Scope** adds up to 32 points (16 for every step above 1; no scope counts as 1), reduced by the progress made: `16 * (scope - 1) * (100 - progress) / 100`. A large project of low priority can therefore still rank high, while a large task that is 90% done is rated almost like a small one that has not been started.


### Storage

One `tasks.json` and one `archive.json` in the user directory contain all active and finished tasks, respectively. Every keyword field is written for every task, even when empty. The default location for tasks is `~/.ftsk/ftsk_user/` (the base `~/.ftsk/` can be moved with `$FTSK_DIR`).

All themes are in one file, `palettes.json` in the base directory. Each thems is an object with one entry per theme, each a flat object of six-digit hex colours (RRGGBB). The configuration settings are stored in `config.json` in the same base directory.

Before writing into a file `FTSK` will make a copy of it and name it `*.json.bak`. Should a file get corrupted, you can restore the last version of it using the backup.

The following is the default folder and file layout:

```
~/.ftsk/config.json               optional; holds task_directory, colors and palette (the theme)
~/.ftsk/palettes.json             all themes (ftsk-pastels and ftsk-fortran, and your own)
~/.ftsk/ftsk_user/tasks.json      the open tasks
~/.ftsk/ftsk_user/archive.json    the finished tasks
~/.ftsk/ftsk_user/*.json.bak      the previous version of each file, copied before every write
```

A single task entry in `tasks.json` may look like this:

```json
{
  "tasks": [
    {
      "id": 1,
      "name": "Gib Seeb",
      "note": "",
      "date_i": "2026-12-17",
      "date_d": "2026-12-18",
      "date_f": "",
      "time": "",
      "priority": 3,
      "tags": ["bird"],
      "progress": 0,
      "complete": false,
      "repeat": ""
    }
  ]
}
```

Dates are in `"YYYY-MM-DD"` strings, `""` when not set. Every key is always written, even when empty (`tags` is then `[]`). Priority is 1 (highest) to 3 (lowest), 0 = unset; `repeat` is `""`(empty) or uses the specified (e.g., `"2d"`). 


### Perfect Compatibility between FTSK, FTSK-TUI and FTSK-TUI

All versions of `FTSK` (`ftsk`, `ftsk.tui` and `ftsk-gui`) share the same style of configuration files and task storage. If the user directories are set to the same (or left as default), you can manage the same tasks with different interfaces (CLI, TUI, GUI). For example, a task created through command line will show up in the TUI and GUI versions, and vice versa.


### Licence
`ftsk-gui` is realsed under the MIT licence.


## <span style="color:#734f96">Get and Install</span>

### Single Line Install

To skip building, install the ready-made package from the channel:

```sh
pixi global install -c https://prefix.dev/channels/@sebastian-mutz/feather-forge/ -c conda-forge ftsk-gui
```

### Build, Run and Install (Pixi)

[Pixi](https://pixi.sh) provides the compiler, fpm and all other tools from conda-forge, so
nothing else needs to be installed. In the folder of the package:

```sh
pixi run update               # fetch or refresh the dependencies
pixi run build                # build ftsk-gui
pixi run gui                  # run it
pixi run install              # build and copy ftsk-gui to ~/.local/bin
pixi run install /usr/local   # ... or to another prefix (/usr/local/bin)
```

`build`, `gui` and `install` run `update` first. The installed program finds its libraries
through the pixi environment of the package folder, so keep the folder after installing.

`ftsk-gui` uses `ftsk` as a dependency (`../ftsk` in `fpm.toml`), so the `ftsk` folder
must be next to the `ftsk-gui` folder (clone both repositories into the same parent folder).


### Build, Run and Install (FPM)

Requires a Fortran compiler (gfortran), a C++ compiler (qt-fortran), Qt 6.7 or newer (older versions are too old for qt-fortran), Python, the [Fortran Package Manager](https://github.com/fortran-lang/fpm) and git (fpm fetches ftsk and qt-fortran).

In the folder of the package, set all up with the commands:

```sh
fpm update                                       # fetch the dependencies (once, or to refresh them)
eval "$(python build/dependencies/qt-fortran/tools/fpm_qt.py --env)"   # Qt paths, for this shell only
```

You can then ...

1. ... build the package with:

    ```sh
    fpm build --profile release                      # compile only
    ```

2. ... run the package (without installation) with:

    ```sh
    fpm run --profile release                        # build if needed, then run from the build folder
    ```

3. ... or install the package with:

    ```sh
    fpm install --profile release --prefix ~/.local  # build if needed, then copy ftsk-gui to ~/.local/bin
    ```

### Use FTSK-GUI 

Once installed, you simply run the command `ftsk-gui` or select the app from your app launcher.
    
    
### Note on LLM Use

The creation of `ftsk-gui` was LLM supported.    
    
    
### Supported Platforms

`FTSK-GUI` currently work on Linux distributions and macOS.


## <span style="color:#734f96">Technology</span>

Modern `Fortran`, [json-fortran](https://github.com/jacobwilliams/json-fortran), [qt-fortran](https://github.com/jacobwilliams/qt-fortran), [Fortran Package Manager](https://github.com/fortran-lang/fpm)

![FTSK Logo](./media/powered_by_Fortran_wide.png)
