module ftsk_gui

! |--------------------------------------------------------------------|
! | ftsk-gui - gui for fast task (a fortran task manager)              |
! |                                                                    |
! | about                                                              |
! | -----                                                              |
! | A Qt window (qt-fortran) with five tabs like the tui: Dashboard,   |
! | Tasks (open tasks or the archive), Calendar, Config and Info.      |
! | Every listed task is a row with a tick box; ticking it finishes    |
! | the task. All task work goes through ftsk_api (nothing else of     |
! | ftsk is used). The row widgets are made once and reused: a         |
! | refresh only changes their text and hides the unused ones.         |
! |                                                                    |
! | license : MIT                                                      |
! | author  : Sebastian G. Mutz (sebastian@mutz.science)               |
! |--------------------------------------------------------------------|

!! Qt-based GUI for ftsk.

  ! load modules
  use :: qt
  use :: ftsk_api

  ! basic options
  implicit none
  private

  ! declare public procedures
  public :: s_run_gui

  ! lists of tasks: dashboard (4), tasks tab, calendar
  integer, parameter :: a_over           = 1  !! overdue
  integer, parameter :: a_today          = 2  !! due today
  integer, parameter :: a_up             = 3  !! due this week
  integer, parameter :: a_none           = 4  !! other tasks
  integer, parameter :: a_list           = 5  !! tasks tab
  integer, parameter :: a_cal            = 6  !! calendar day: no time of day
  integer, parameter :: n_area           = 18 !! lists: 6 + 12 slots
  integer, parameter :: area_cap(n_area) = &
    [50, 50, 5, 5, 200, 50, spread(20, 1, 12)] !! rows per list

  ! sort orders (as in the tui)
  character(len=5), parameter :: sort_key(4) = &
    [character(len=5) :: 'due', 'pr', 'tag', 'score']

  ! keywords of a task line: buttons, their colours and hints
  character(len=5) , parameter :: field_kw(8)  = &
      [character(len=5) :: 'pr:', 'sc:', 'due:', 'tim:', 'prog:', 'tag:', &
                           're:', 'note:']
  character(len=7) , parameter :: field_bg(8)  = &
      [character(len=7) :: '#1c305e', '#17447b', '#24659a', '#286781', &
                           '#296761', '#477550', '#637952', '#7c7e53']
  character(len=7) , parameter :: field_fg(8)  = &
      [character(len=7) :: '#e3e3e3', '#e3e3e3', '#e3e3e3', '#e3e3e3', &
                           '#e3e3e3', '#e3e3e3', '#e3e3e3', '#e3e3e3']
  character(len=18), parameter :: field_txt(8) = [character(len=18) :: &
    'priority [1-3]', 'scope [1-3]', 'due [date]', 'time [HHMM]', &
    'progress [0-99]', 'tag [word]', 'repeat [N d/w/m/y]', 'note [text]']
  character(len=44), parameter :: field_tip(8) = [character(len=44) :: &
    'priority 1 (highest) to 3  (pr:)', 'scope 1 (small) to 3 (large)  (sc:)', &
    'date: today, fri, +3d, 2026-12-31  (due:)', &
    'time of day, needs a due date  (tim:)', &
    'percent done  (prog:)', 'a tag, several allowed  (tag:)', &
    'every Np, e.g. 1d 2w 1m 1y  (re:)', 'text to the end of the line']

  ! month names for the calendar title
  character(len=9), parameter :: month_name(12) = [character(len=9) :: &
    'January', 'February', 'March', 'April', 'May', 'June', 'July', &
    'August', 'September', 'October', 'November', 'December']

  ! the round symbol (UTF-8): one per scope step on a card
  character(len=3), parameter :: dot = achar(226)//achar(151)//achar(143)

  ! tasks tab: widths (pixels) of the dots column and of the columns
  ! due, time, progress, repeat and tag (the name takes the rest)
  integer, parameter :: dot_w    = 50
  integer, parameter :: col_w(5) = [100, 50, 50, 40, 130]

  ! tells a slot which widget sent the signal
  type :: row_ref
    integer :: area = 0 !! list (0 = none)
    integer :: idx  = 0 !! row, cell or button
  end type row_ref

  ! one row of a list: tick box and the task as text
  type :: task_row
    type(QWidget)     :: holder !! the whole row
    type(QCheckBox)   :: tick   !! ticking finishes the task
    type(QPushButton) :: label  !! the task (click selects it)
    type(QLabel)      :: text   !! the text on the button
    type(QLabel)      :: due    !! card: (due date), coloured
    type(QLabel)      :: dots   !! card: scope as dots, priority colour
    type(QLabel)      :: tim    !! tasks tab: time of day
    type(QLabel)      :: prog   !! tasks tab: progress
    type(QLabel)      :: rep    !! tasks tab: repeat
    type(QLabel)      :: tags   !! tasks tab: tags
    type(row_ref)     :: ref    !! slot data
    integer(ftsk_i4)  :: id = 0 !! task in this row (0 = none)
  end type task_row

  ! a list: a box with a heading and its rows
  type :: task_area
    type(QWidget)               :: box       !! the list
    type(QLabel)                :: title     !! heading
    type(task_row), allocatable :: rows(:)   !! the rows
    integer                     :: shown = 0 !! rows in use
  end type task_area

  ! widgets and state of the program
  type(QMainWindow) :: window     !! the window
  type(QStatusBar)  :: status_bar !! messages
  type(QTabWidget)  :: tabs       !! the tabs

  logical          :: dark       = .false.   !! dark Qt theme?
  character(len=7) :: card_bg    = '#f0f0f0' !! card colour
  character(len=7) :: card_sel   = '#e0e0e0' !! selected card
  character(len=7) :: col_dim    = '#7a7a7a' !! dim text
  character(len=7) :: col_yellow = '#a67c00' !! priority 2, soon
  character(len=7) :: col_red    = '#c0392b' !! priority 1, overdue
  character(len=7) :: col_cyan   = '#007b83' !! names of fields

  character(len=64), allocatable :: themes(:) !! theme names

  character(len=64) :: sty_head = '' !! style: section headings
  character(len=64) :: sty_sel  = '' !! style: selected day
  character(len=64) :: sty_cols = '' !! style: column headings

  type(task_area)     , target :: area(n_area) !! the lists
  type(QLabel)                 :: dash_head    !! dashboard heading
  type(QLabel)                 :: col_head(8)  !! tasks tab: column headings
  type(QLabel)                 :: heads(12)    !! headings
  integer                      :: n_head = 0   !! headings made
  type(QLabel)                 :: det_head(2)  !! task details
  type(QLabel)                 :: dash_note    !! "nothing due"
  type(QLineEdit)              :: dash_edit    !! dashboard: new task
  type(QPushButton)            :: dash_add     !! dashboard: Add
  type(QRadioButton)           :: rb_active    !! tasks: open tasks
  type(QRadioButton)           :: rb_archive   !! tasks: archive
  type(QComboBox)              :: sort_box     !! tasks: sort order
  type(QLineEdit)              :: filter_edit  !! tasks: filter words
  type(QLineEdit)              :: line_edit    !! tasks: task line
  type(QLabel)                 :: line_label   !! New / Modify task
  type(QPushButton)            :: btn_save     !! Add / Save
  type(QPushButton)            :: btn_new      !! back to a new task
  type(QWidget)                :: edit_box     !! tasks: edit part
  type(QSvgRenderer)           :: logo_svg     !! the logo
  type(QPushButton)            :: field_btn(8) !! keyword buttons
  type(row_ref)       , target :: field_ref(8) !! slot data
  type(QScrollArea)            :: list_scroll  !! tasks: the list
  type(QtfEventFilter)         :: keys         !! arrow keys
  type(QPushButton)            :: btn_delete   !! delete (edit bar)
  type(QPushButton)            :: btn_adel     !! delete (archive)
  type(QWidget)                :: arch_box     !! archive buttons
  type(QPushButton)            :: btn_clear    !! clear archive
  type(QLabel)                 :: list_info    !! tasks: count
  type(QLabel)                 :: detail       !! tasks: details
  type(QPushButton)            :: cal_prev     !! calendar: month back
  type(QPushButton)            :: cal_next     !! calendar: month on
  type(QPushButton)            :: cal_now      !! calendar: today
  type(QLabel)                 :: cal_title    !! calendar: month
  type(QLabel)                 :: cal_info     !! calendar: day
  type(QLabel)                 :: cal_detail   !! calendar: details
  type(QLabel)                 :: week_lbl(7)  !! weekday names
  type(QPushButton)            :: day_btn(42)  !! days (six weeks)
  type(row_ref)       , target :: day_ref(42)  !! slot data
  type(QComboBox)              :: theme_box    !! config: theme
  type(QLabel)                 :: slot_lbl(13) !! time slot names
  type(QLineEdit)              :: dir_edit     !! config: directory

  type(ftsk_typ_task), allocatable :: all_tasks(:)  !! open tasks
  type(ftsk_typ_task), allocatable :: arch_tasks(:) !! archive
  type(ftsk_typ_task), allocatable :: view(:)       !! tasks tab list
  type(ftsk_typ_task), allocatable :: cal_view(:)   !! calendar list

  type(ftsk_typ_query) :: query                  !! filter and sort
  logical              :: show_archive = .false. !! archive shown?
  logical              :: filling      = .false. !! rows filling
  integer(ftsk_i4)     :: sel_id       = 0       !! selected task
  integer(ftsk_i4)     :: cal_sel      = 0       !! selected (calendar)
  integer(ftsk_i4)     :: cal_day      = 0       !! selected date
  integer(ftsk_i4)     :: today_number = 0       !! today

contains

! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_run_gui()

! ==== Description
!! Starts the program: loads the settings, builds the window and runs it
!! until it is closed.

! ==== Declarations
  type(QApplication) :: app      !! the Qt application
  type(QPalette)     :: pal      !! colours of the Qt theme
  type(QIcon)        :: icon     !! the application icon
  integer(ftsk_i4)   :: today(3) !! today
  integer            :: ierr     !! exit code

! ==== Instructions

! ---- settings and today

  call ftsk_load_config()
  call ftsk_today(today)
  today_number = ftsk_date2num(today)
  cal_day = today_number

! ---- the window with its tabs

  ! Qt must exist before its palette can be read
  app = QApplication()
  pal = QApplication_palette()
  dark = pal%isDark()
  ! colours of the cards (Qt theme) and of the text (theme of ftsk)
  call s_make_colours(pal)
  call s_theme_colours()
  ! the logo is drawn from SVG text; it is also the window icon
  logo_svg = QSvgRenderer(f_logo_svg())
  icon = logo_svg%toIcon(64, 64)
  window = QMainWindow()
  call window%setWindowTitle('FTSK - Fast Task')
  call window%setWindowIcon(icon)
  ! one build routine per tab, in the order of the tabs
  tabs = QTabWidget()
  call s_build_dashboard()
  call s_build_tasks()
  call s_build_calendar()
  call s_build_config()
  call s_build_info()
  call window%setCentralWidget(tabs)
  status_bar = window%statusBar()

! ---- fill it, react to changes of tab, show

  ! fill every tab with the tasks
  call s_refresh()
  call tabs%currentChanged%connect(on_tab)
  ! the key presses of the window (arrow keys) go to on_key
  keys = QtfEventFilter(window)
  call keys%keyPressEvent%connect(on_key)
  call window%resize(1000, 720)
  call window%show()
  call window%setFocus()
  ierr = app%exec()

end subroutine s_run_gui


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_make_area(a, layout, title, clickable, stretch)

! ==== Description
!! Makes list a: a heading (if there is a title) and its rows, all hidden
!! for now, and puts it into the layout. Ticking a row finishes its task;
!! clicking its text selects it if the list is clickable.

! ==== Declarations
  integer          , intent(in) :: a         !! list
  class(QBoxLayout), intent(in) :: layout    !! where the list goes
  character(len=*) , intent(in) :: title     !! heading ('' = none)
  logical          , intent(in) :: clickable !! can rows be selected?
  integer          , intent(in) :: stretch   !! share of a row
  type(QVBoxLayout)             :: lay       !! layout of the list
  type(QHBoxLayout)             :: hb, hl    !! layout of a row, of its text
  type(task_row)   , pointer    :: r         !! a row
  integer                       :: i         !! loop index

! ==== Instructions

! ---- the box and its heading

  ! one box per list: its heading on top, the cards below
  area(a)%box = QWidget()
  lay = QVBoxLayout(area(a)%box)
  call lay%setContentsMargins(0, 0, 0, 0)
  call lay%setSpacing(merge(2, 6, a .ge. a_cal))
  area(a)%title = QLabel(title)
  call area(a)%title%setStyleSheet('font-weight: bold; padding-top: 10px;')
  call lay%addWidget(area(a)%title)
  if (len_trim(title) .eq. 0) call area(a)%title%hide()

! ---- the rows

  ! the cards are made once; later they are only filled, shown or hidden
  allocate(area(a)%rows(area_cap(a)))
  do i = 1, area_cap(a)
    r => area(a)%rows(i)
    ! a row is a tick box and a card
    r%holder = QWidget()
    hb = QHBoxLayout(r%holder)
    call hb%setContentsMargins(0, 0, 0, 0)
    call hb%setSpacing(6)
    r%tick = QCheckBox()
    r%label = QPushButton()
    call r%label%setFocusPolicy(Qt_NoFocus)
    call r%tick%setFocusPolicy(Qt_NoFocus)
    ! the card is a button with dots (scope), name and due date inside
    hl = QHBoxLayout(r%label)
    call hl%setContentsMargins(4, 2, 4, 2)
    r%text = QLabel()
    r%due = QLabel()
    r%dots = QLabel()
    call r%dots%setFixedWidth(dot_w)
    call hl%setSpacing(6)
    call hl%addWidget(r%dots)
    if (a .eq. a_list) then
      ! tasks tab: the name takes the room, then the columns (as in the tui)
      r%tim = QLabel()
      r%prog = QLabel()
      r%rep = QLabel()
      r%tags = QLabel()
      call hl%addWidget(r%text, 1)
      call hl%addWidget(r%due)
      call hl%addWidget(r%tim)
      call hl%addWidget(r%prog)
      call hl%addWidget(r%rep)
      call hl%addWidget(r%tags)
      call r%due%setFixedWidth(col_w(1))
      call r%tim%setFixedWidth(col_w(2))
      call r%prog%setFixedWidth(col_w(3))
      call r%rep%setFixedWidth(col_w(4))
      call r%tags%setFixedWidth(col_w(5))
    else
      call hl%addWidget(r%text)
      call hl%addWidget(r%due)
      call hl%addStretch()
    endif
    call hb%addWidget(r%tick)
    call hb%addWidget(r%label, 1)
    ! signals: ticking finishes the task, clicking the card selects it
    r%ref = row_ref(a, i)
    call r%tick%toggled%connect(on_tick, r%ref)
    if (clickable) call r%label%clicked%connect(on_pick, r%ref)
    call lay%addWidget(r%holder)
    call r%holder%hide()
  enddo

! ---- into the page

  call layout%addWidget(area(a)%box, stretch)

end subroutine s_make_area


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_make_columns(layout)

! ==== Description
!! The column headings above the list of the tasks tab (PR/SC, TASK, DUE,
!! TIM, PROG, RE, TAG). Every heading has the width of its column plus the
!! gap of the card (6 pixels); the first starts 4 pixels inside the card
!! (its margin), the last reaches the right edge of the card, so the texts
!! stand above the columns. A label of the same colour in front covers the
!! room of the tick boxes, so the headings cover the whole line.

! ==== Declarations
  class(QBoxLayout), intent(in) :: layout !! where the headings go
  type(QHBoxLayout)             :: hb     !! the row of headings
  type(QCheckBox)               :: tick   !! only to measure the tick box
  type(QSize)                   :: hint   !! size of a tick box
  character(len=5) , parameter  :: txt(7) = [character(len=5) :: &
    'PR/SC', 'TASK', 'DUE', 'TIM', 'PROG', 'RE', 'TAG'] !! headings
  integer                       :: i      !! loop index

! ==== Instructions
  hb = QHBoxLayout()
  call hb%setContentsMargins(0, 0, 0, 0)
  call hb%setSpacing(0)

  ! ---- the room of the tick boxes (and their gap of 6 pixels); it has
  ! the colour of the headings, so that they cover the whole line
  tick = QCheckBox()
  hint = tick%sizeHint()
  col_head(8) = QLabel()
  call col_head(8)%setFixedWidth(hint%width + 6)
  call hb%addWidget(col_head(8))

  ! ---- one label per column
  do i = 1, 7
    col_head(i) = QLabel(trim(txt(i)))
    call hb%addWidget(col_head(i), merge(1, 0, i .eq. 2))
  enddo
  call col_head(1)%setFixedWidth(dot_w + 6 + 4)
  do i = 3, 7
    call col_head(i)%setFixedWidth(col_w(i - 2) + 6 + merge(8, 0, i .eq. 7))
  enddo
  call layout%addLayout(hb)

end subroutine s_make_columns


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_scroll(inner) result(scroll)

! ==== Description
!! A scroll area around a widget (lists can be longer than the window).

! ==== Declarations
  class(QWidget)   , intent(in) :: inner  !! the widget to scroll
  type(QScrollArea)             :: scroll !! the scroll area

! ==== Instructions
  scroll = QScrollArea()
  call scroll%setWidget(inner)
  call scroll%setWidgetResizable(.true.)

end function f_scroll


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_build_dashboard()

! ==== Description
!! Tab 1, "Dashboard": the same as plain `ftsk`: a heading with the
!! counts (it stays on top), then, in a scroll area, two columns: the
!! overdue tasks, those due today and those due this week; and the other
!! tasks. Below it a line to add a task.

! ==== Declarations
  type(QWidget)     :: page !! the tab
  type(QWidget)     :: body !! what scrolls
  type(QVBoxLayout) :: tab  !! layout of the tab
  type(QHBoxLayout) :: cols !! the two columns
  type(QVBoxLayout) :: lay  !! left column: tasks with a due date
  type(QVBoxLayout) :: rgt  !! right column: tasks without
  type(QHBoxLayout) :: row  !! the new task line

! ==== Instructions

! ---- the heading stays on top, only the cards scroll

  page = QWidget()
  tab = QVBoxLayout(page)
  dash_head = QLabel()
  call tab%addWidget(dash_head)
  body = QWidget()
  ! two columns inside the scroll area
  cols = QHBoxLayout(body)
  lay = QVBoxLayout()
  rgt = QVBoxLayout()
  dash_note = QLabel()
  ! left column: tasks with a due date up to a week ahead
  call s_make_area(a_over, lay, 'OVERDUE', .false., 0)
  call s_make_area(a_today, lay, 'DUE TODAY', .false., 0)
  call s_make_area(a_up, lay, 'UPCOMING (THIS WEEK)', .false., 0)
  call lay%addWidget(dash_note)
  call lay%addStretch()
  ! right column: all other tasks
  call s_make_area(a_none, rgt, 'OTHER', .false., 0)
  call rgt%addStretch()
  call cols%addLayout(lay, 1)
  call cols%addLayout(rgt, 1)
  call tab%addWidget(f_scroll(body), 1)

! ---- a new task from the dashboard (the same line as in the tasks tab)

  call tab%addWidget(f_heading('ADD TASK'))
  ! the task line is read by ftsk, as in the tasks tab
  dash_edit = QLineEdit()
  call dash_edit%setPlaceholderText('Write report pr:1 due:fri tag:work')
  dash_add = QPushButton('Add')
  call dash_add%setToolTip('Create a task from the line (Enter)')
  row = QHBoxLayout()
  call row%addWidget(QLabel('New task:'))
  call row%addWidget(dash_edit, 1)
  call row%addWidget(dash_add)
  call tab%addLayout(row)
  call dash_edit%returnPressed%connect(on_dash_add)
  call dash_add%clicked%connect(on_dash_add)
  call tabs%addTab(page, 'Dashboard')

end subroutine s_build_dashboard


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_fields() result(fields)

! ==== Description
!! The line "Add field:" with one coloured button per keyword.

! ==== Declarations
  type(QHBoxLayout) :: fields !! the line
  integer           :: k      !! loop index

! ==== Instructions
  fields = QHBoxLayout()
  call fields%addWidget(QLabel('Add field:'))
  do k = 1, size(field_kw)
    ! the full name of the keyword and its value type, a colour, a tooltip
    field_btn(k) = QPushButton(trim(field_txt(k)))
    call field_btn(k)%setFocusPolicy(Qt_NoFocus)
    call field_btn(k)%setStyleSheet('QPushButton { background-color: ' // &
      field_bg(k) // '; color: ' // field_fg(k) // &
      '; border: none; ' // &
      'border-radius: 3px; padding: 3px 10px; }')
    call field_btn(k)%setToolTip(trim(field_tip(k)))
    ! the button number tells on_field which keyword to add
    field_ref(k) = row_ref(0, k)
    call field_btn(k)%clicked%connect(on_field, field_ref(k))
    call fields%addWidget(field_btn(k))
  enddo
  call fields%addStretch()

end function f_fields


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_build_tasks()

! ==== Description
!! Tab 2, "Tasks": a switch between the open tasks and the archive, the
!! sort order and a filter, the list, the details of the selected task,
!! and (open tasks only) the edit bar: a button for every keyword of the
!! task line and one line that adds a new task, or changes the selected
!! one, with its Add / Save and New buttons.

! ==== Declarations
  type(QWidget)     :: page, body !! the tab, what scrolls
  type(QVBoxLayout) :: lay, lb    !! layout of the tab, of the list
  type(QVBoxLayout) :: eb         !! layout of the edit bar
  type(QHBoxLayout) :: top        !! sort and filter
  type(QHBoxLayout) :: mode       !! active or archive
  type(QHBoxLayout) :: row        !! label, line and buttons
  type(QHBoxLayout) :: bot        !! buttons below the list
  type(QFrame)      :: line       !! separator
  integer           :: k          !! loop index

! ==== Instructions

! ---- the switch between open tasks and the archive, on top of all

  page = QWidget()
  lay = QVBoxLayout(page)
  call lay%addWidget(f_heading('TASK LIST'))
  rb_active = QRadioButton('Active')
  rb_archive = QRadioButton('Archive')
  call rb_active%setChecked(.true.)
  ! no keyboard focus, so the arrow keys still switch tabs and select tasks
  call rb_active%setFocusPolicy(Qt_NoFocus)
  call rb_archive%setFocusPolicy(Qt_NoFocus)
  mode = QHBoxLayout()
  call mode%addWidget(rb_active)
  call mode%addWidget(rb_archive)
  call mode%addStretch()
  call lay%addLayout(mode)

! ---- sort and filter

  sort_box = QComboBox()
  ! the sort orders are those of ftsk and the tui
  do k = 1, size(sort_key)
    call sort_box%addItem(trim(sort_key(k)))
  enddo
  call sort_box%setToolTip('Sort order')
  filter_edit = QLineEdit()
  ! the hint lists the filter words; Enter applies them (on_filter)
  call filter_edit%setPlaceholderText( &
    'pr:1  due:today  tag:work  re:any  overdue  text   (Enter applies)')
  top = QHBoxLayout()
  call top%addWidget(QLabel('Sort:'))
  call top%addWidget(sort_box)
  call top%addWidget(QLabel('Filter:'))
  call top%addWidget(filter_edit, 1)
  call lay%addLayout(top)

! ---- the count, the list and the details

  list_info = QLabel()
  call lay%addWidget(list_info)
  body = QWidget()
  ! only the cards scroll, the rest of the tab stays in place
  lb = QVBoxLayout(body)
  call lb%setContentsMargins(0, 0, 0, 0)
  call s_make_columns(lb)
  call s_make_area(a_list, lb, '', .true., 0)
  call lb%addStretch()
  list_scroll = f_scroll(body)
  call list_scroll%setFocusPolicy(Qt_NoFocus)
  call lay%addWidget(list_scroll, 1)
  det_head(1) = f_heading('TASK DETAILS')
  call lay%addWidget(det_head(1))
  detail = QLabel()
  ! a long note continues on the next line (it does not widen the window)
  call detail%setWordWrap(.true.)
  call lay%addWidget(detail)

! ---- edit bar: the task line, then the keyword buttons (open tasks only)

  edit_box = QWidget()
  eb = QVBoxLayout(edit_box)
  call eb%setContentsMargins(0, 0, 0, 0)
  call eb%addWidget(f_heading('ADD OR MODIFY TASK'))
  ! the task line with its buttons; label and Add / Save follow the selection
  line_label = QLabel('New task:')
  call line_label%setFixedWidth(90)
  line_edit = QLineEdit()
  call line_edit%setPlaceholderText( &
    'Write report pr:1 due:fri tag:work')
  btn_save = QPushButton('Add')
  btn_delete = QPushButton('Delete')
  call btn_delete%setToolTip('Delete the selected task')
  btn_new = QPushButton('New')
  call btn_new%setToolTip('Stop modifying: write a new task')
  row = QHBoxLayout()
  call row%addWidget(line_label)
  call row%addWidget(line_edit, 1)
  call row%addWidget(btn_save)
  call row%addWidget(btn_delete)
  ! a thin vertical line sets the New button apart
  line = QFrame()
  call line%setFrameShape(QFrame_VLine)
  call line%setFrameShadow(QFrame_Sunken)
  call row%addWidget(line)
  call row%addWidget(btn_new)
  call eb%addLayout(row)
  ! keyword buttons
  call eb%addLayout(f_fields())
  call lay%addWidget(edit_box)

! ---- buttons

  btn_adel = QPushButton('Delete')
  btn_clear = QPushButton('Clear archive')
  arch_box = QWidget()
  bot = QHBoxLayout(arch_box)
  call bot%setContentsMargins(0, 0, 0, 0)
  call bot%addStretch()
  call bot%addWidget(btn_adel)
  call bot%addWidget(btn_clear)
  call lay%addWidget(arch_box)

! ---- signals

  call rb_archive%toggled%connect(on_mode)
  call sort_box%currentIndexChanged%connect(on_sort)
  call filter_edit%returnPressed%connect(on_filter)
  call line_edit%returnPressed%connect(on_save)
  call btn_save%clicked%connect(on_save)
  call btn_new%clicked%connect(on_new)
  call btn_delete%clicked%connect(on_delete)
  call btn_adel%clicked%connect(on_delete)
  call btn_clear%clicked%connect(on_clear)
  call tabs%addTab(page, 'Tasks')

end subroutine s_build_tasks


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_build_calendar()

! ==== Description
!! Tab 3, "Calendar": the month as a grid of days (weeks start on
!! Monday; days with tasks are in bold yellow, today has a frame, the
!! selected date is highlighted), the buttons for the months, and the
!! details of the selected task under it. At the right the open tasks of
!! the selected day in 12 time slots of 2 hours.

! ==== Declarations
  type(QWidget)     :: page, body !! the tab, what scrolls
  type(QHBoxLayout) :: lay        !! layout of the tab
  type(QVBoxLayout) :: left, lb   !! the left column, the time slots
  type(QVBoxLayout) :: right      !! the right column
  type(QHBoxLayout) :: top        !! the row with the month
  type(QGridLayout) :: grid       !! the days
  type(QHBoxLayout) :: hours      !! label and cards of a time slot
  character(len=2)  :: wd(7)      !! weekday names
  character(len=5)  :: txt        !! text of an hour label
  integer           :: k          !! loop index

! ==== Instructions

! ---- the month and its buttons

  page = QWidget()
  lay = QHBoxLayout(page)
  left = QVBoxLayout()
  cal_prev = QPushButton('<')
  cal_next = QPushButton('>')
  cal_now = QPushButton('Today')
  cal_title = QLabel()
  call cal_title%setStyleSheet('font-weight: bold; font-size: 14pt;')
  top = QHBoxLayout()
  ! fixed width: the grid keeps its size in every month
  call cal_title%setFixedWidth(210)
  call top%addWidget(cal_title)
  call top%addWidget(cal_prev)
  call top%addWidget(cal_next)
  call top%addWidget(cal_now)
  call top%addStretch()
  call left%addLayout(top)

! ---- the grid: weekday names, then six weeks of days

  wd = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
  grid = QGridLayout()
  do k = 1, 7
    week_lbl(k) = QLabel(wd(k))
    call week_lbl(k)%setAlignment(Qt_AlignCenter)
    call grid%addWidget(week_lbl(k), 0, k - 1)
  enddo
  ! 42 day buttons (6 weeks), filled by s_fill_calendar
  do k = 1, 42
    day_btn(k) = QPushButton()
    call day_btn(k)%setFixedHeight(28)
    day_ref(k) = row_ref(0, k)
    call day_btn(k)%clicked%connect(on_day, day_ref(k))
    call grid%addWidget(day_btn(k), (k - 1)/7 + 1, mod(k - 1, 7))
  enddo
  call left%addLayout(grid)

! ---- the tasks of the selected day

  det_head(2) = f_heading('TASK DETAILS')
  call left%addWidget(det_head(2))
  cal_detail = QLabel()
  call cal_detail%setWordWrap(.true.)
  call left%addWidget(cal_detail)
  call left%addStretch()
  call lay%addLayout(left, 2)
  body = QWidget()
  lb = QVBoxLayout(body)
  call lb%setContentsMargins(0, 0, 0, 0)
  call lb%setSpacing(2)
  hours = QHBoxLayout()
  ! the day view: a row for all-day tasks, then 12 rows of 2 hours,
  ! each with a label and a list of cards
  slot_lbl(1) = f_hour_label('all day')
  call hours%addWidget(slot_lbl(1), 0, &
                       ior(Qt_AlignLeft, Qt_AlignTop))
  call s_make_area(a_cal, hours, '', .true., 1)
  call lb%addLayout(hours)
  do k = 0, 11
    hours = QHBoxLayout()
    write(txt, '(I2.2,A)') 2*k, ':00'
    slot_lbl(k + 2) = f_hour_label(txt)
    call hours%addWidget(slot_lbl(k + 2), 0, &
                         ior(Qt_AlignLeft, Qt_AlignTop))
    call s_make_area(a_cal + 1 + k, hours, '', .true., 1)
    call lb%addLayout(hours)
  enddo
  call lb%addStretch()
  ! right column: the heading of the day above the scrolling day view
  right = QVBoxLayout()
  cal_info = QLabel()
  call right%addWidget(cal_info)
  call right%addWidget(f_scroll(body), 1)
  call lay%addLayout(right, 3)

! ---- signals

  call cal_prev%clicked%connect(on_prev)
  call cal_next%clicked%connect(on_next)
  call cal_now%clicked%connect(on_now)
  call tabs%addTab(page, 'Calendar')

end subroutine s_build_calendar


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_build_config()

! ==== Description
!! Tab 4, "Config": the user directory (the folder with the task files).
!! A new directory is used after Enter or the button; existing task files
!! are not moved.

! ==== Declarations
  type(QWidget)     :: page    !! the tab
  type(QVBoxLayout) :: lay     !! layout of the tab
  type(QHBoxLayout) :: row     !! path and button
  type(QLabel)      :: heading !! "User Directory"
  type(QLabel)      :: theme_h !! "Theme"
  type(QPushButton) :: change  !! apply the path
  character(len=16) :: scheme  !! "ansi" or "palette"
  character(len=64) :: current !! name of the current theme
  integer           :: k       !! loop index

! ==== Instructions
  page = QWidget()
  lay = QVBoxLayout(page)
  ! the folder with the task files
  heading = f_heading('USER DIRECTORY')
  dir_edit = QLineEdit()
  change = QPushButton('Change')
  row = QHBoxLayout()
  call row%addWidget(dir_edit, 1)
  call row%addWidget(change)
  call lay%addWidget(heading)
  call lay%addLayout(row)
  call lay%addWidget( &
    QLabel('A full path. Existing task files are not moved.'))

! ---- the theme: the colours of the text, shared with ftsk and ftsk-tui

  theme_h = f_heading('THEME')
  theme_box = QComboBox()
  call theme_box%addItem('System Colours')
  ! entry 0 is System Colours, then the themes of palettes.json
  call ftsk_get_themes(themes)
  do k = 1, size(themes)
    call theme_box%addItem(trim(themes(k)))
  enddo
  ! select the theme that is in use
  call ftsk_get_colors(scheme)
  call ftsk_get_theme(current)
  if (trim(scheme) .eq. 'palette') then
    do k = 1, size(themes)
      if (trim(themes(k)) .eq. trim(current)) call theme_box%setCurrentIndex(k)
    enddo
  endif
  call lay%addWidget(theme_h)
  call lay%addWidget(theme_box)
  call lay%addWidget(QLabel('The colour theme for FTSK.'))
  call lay%addStretch()
  call theme_box%currentIndexChanged%connect(on_theme)
  call dir_edit%returnPressed%connect(on_dir)
  call change%clicked%connect(on_dir)
  call tabs%addTab(page, 'Config')

end subroutine s_build_config


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_build_info()

! ==== Description
!! Tab 5, "Info": what the program is, the author, the code and the
!! licence, then a cheat sheet of the keywords of a task line.

! ==== Declarations
  type(QWidget)      :: page     !! the tab
  type(QVBoxLayout)  :: lay      !! the sections
  type(QGridLayout)  :: sheet    !! the cheat sheet
  type(QGridLayout)  :: grid     !! labels and texts
  type(QHBoxLayout)  :: about    !! the logo and the texts
  type(QLabel)       :: lab      !! a label
  character(len=9)   :: names(4) !! labels
  character(len=200) :: texts(4) !! texts
  character(len=7)   :: head(4)  !! columns of the cheat sheet
  character(len=5)   :: kw(8)    !! keyword
  character(len=1)   :: short(8) !! short form
  character(len=11)  :: mean(8)  !! meaning
  character(len=200) :: vals(8)  !! possible values
  integer            :: i, k     !! loop indices

! ==== Instructions

! ---- the cheat sheet

  ! the table: keyword, short form, meaning and possible values
  head = [character(len=7) :: 'Keyword', 'Short', 'Meaning', 'Values']
  kw = [character(len=5)   :: 'pr:', 'sc:', 'due:', 'tim:', 'prog:', 'tag:', &
                            're:', 'note:']
  short = [':', ' ', '@', '_', '%', '+', ' ', ' ']
  mean = [character(len=11) :: 'priority', 'scope', 'due date', &
          'time of day', 'progress', 'tags', 'repeat', 'note']
  vals(1) = '1 (highest) to 3 (lowest)'
  vals(2) = '1 (small) to 3 (large)'
  vals(3) = 'today, tomorrow, a weekday (fri), YYYY-MM-DD, ' // &
            '+3d / +2w / +1y (from today), or none'
  vals(4) = 'HHMM, e.g. 0930; needs a due date'
  vals(5) = '0 to 99 (percent); finishing sets 100'
  vals(6) = 'words separated by commas (code,work), or repeat the ' // &
            'keyword (tag:code tag:work)'
  vals(7) = 'Np: N a number, p the period d, w, m or y (e.g. 2w); ' // &
            'finishing a task creates the next one'
  vals(8) = 'text to the end of the line, so write it last'
  page = QWidget()
  lay = QVBoxLayout(page)

! ---- about, author, code and licence

  names = [character(len=9) :: 'About', 'Author', 'Code', 'Licence']
  ! the texts come from ftsk, so they are the same in every interface
  texts(1) = ftsk_about_ftsk
  texts(2) = ftsk_about_author
  texts(3) = ftsk_about_code
  texts(4) = ftsk_about_licence
  grid = QGridLayout()
  ! one row per label
  do i = 1, 4
    lab = QLabel(trim(names(i)) // ':')
    call lab%setStyleSheet('font-weight: bold;')
    call grid%addWidget(lab, i - 1, 0, &
                        alignment=ior(Qt_AlignTop, Qt_AlignLeft))
    call grid%addWidget(QLabel(trim(texts(i))), i - 1, 1)
  enddo
  call grid%setColumnStretch(1, 1)
  call lay%addWidget(f_heading('ABOUT FTSK'))
  lab = QLabel()
  ! the logo as a picture, left of the texts
  call lab%setPixmap(QPixmap_fromImage(logo_svg%toImage(96, 96)))
  about = QHBoxLayout()
  call about%addWidget(lab, 0, Qt_AlignTop)
  call about%addLayout(grid, 1)
  call lay%addLayout(about)

  call lay%addSpacing(16)
  call lay%addWidget(f_heading('CHEAT SHEET'))
  ! the table: a bold header row, then one row per keyword
  sheet = QGridLayout()
  do k = 1, 4
    lab = QLabel(trim(head(k)))
    call lab%setStyleSheet('font-weight: bold;')
    call sheet%addWidget(lab, 0, k - 1)
  enddo
  do i = 1, 8
    call sheet%addWidget(QLabel(trim(kw(i))), i, 0, &
                         alignment=Qt_AlignTop)
    call sheet%addWidget(QLabel(short(i)), i, 1, alignment=Qt_AlignTop)
    call sheet%addWidget(QLabel(trim(mean(i))), i, 2, &
                         alignment=Qt_AlignTop)
    lab = QLabel(trim(vals(i)))
    call lab%setWordWrap(.true.)
    call sheet%addWidget(lab, i, 3)
  enddo
  call sheet%setColumnStretch(3, 1)
  call sheet%setSpacing(14)
  call lay%addLayout(sheet)

  call lay%addStretch()
  call tabs%addTab(page, 'Info')

end subroutine s_build_info


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_heading(text) result(lab)

! ==== Description
!! A new section heading (a label in capitals); the colours are set by
!! s_style_headings, which knows every heading made here.

! ==== Declarations
  character(len=*), intent(in) :: text !! the heading
  type(QLabel)                 :: lab  !! the label

! ==== Instructions
  lab = QLabel(text)
  ! remember the label, so s_style_headings can colour it later
  n_head = n_head + 1
  heads(n_head) = lab

end function f_heading


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_style_headings()

! ==== Description
!! Gives all headings their look: bold, on the banner colour of the theme
!! (the dashboard title is bigger and has no background). With the Qt
!! theme there are no colours.

! ==== Declarations
  integer :: i !! loop index

! ==== Instructions
  ! the headings made by f_heading
  do i = 1, n_head
    call heads(i)%setStyleSheet('font-weight: bold; padding: 3px 6px; ' // &
      trim(sty_head))
  enddo
  ! the headings of the dashboard lists
  do i = a_over, a_none
    call area(i)%title%setStyleSheet('font-weight: bold; ' // &
      'padding: 3px 6px; ' // trim(sty_head))
  enddo
  ! the column headings of the tasks tab: with padding at their left edge
  do i = 1, 7
    call col_head(i)%setStyleSheet('font-weight: bold; ' // &
      'padding-left: ' // merge('4', '6', i .eq. 1) // 'px; ' // &
      trim(sty_cols))
  enddo
  call col_head(2)%setStyleSheet('font-weight: bold; ' // trim(sty_cols))
  call col_head(8)%setStyleSheet(trim(sty_cols))
  ! the dashboard title: bigger, without a background
  call dash_head%setStyleSheet('font-weight: bold; font-size: 14pt; ' // &
    'padding: 3px 6px;')
  ! the heading of the day in the calendar: like the other headings
  call cal_info%setStyleSheet('font-weight: bold; padding: 3px 6px; ' // &
    trim(sty_head))

end subroutine s_style_headings


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_refresh()

! ==== Description
!! Reads the tasks again and fills every tab. The signals of the rows are
!! ignored meanwhile (setting a tick box would otherwise look like the
!! user finishing a task).

! ==== Declarations
  integer(ftsk_i4)   :: today(3) !! today
  character(len=512) :: dir      !! user directory
  integer            :: i        !! loop index

! ==== Instructions
  filling = .true.
  ! read the files again (ftsk may have changed them)
  call ftsk_read_tasks(all_tasks)
  call ftsk_read_tasks(arch_tasks, archived=.true.)
  call ftsk_today(today)
  today_number = ftsk_date2num(today)
  ! fill the tabs and colour the headings
  call s_fill_dashboard()
  call s_fill_list()
  call s_fill_calendar()
  call s_style_headings()
  ! the hour labels of the calendar follow the theme
  do i = 1, size(slot_lbl)
    call slot_lbl(i)%setStyleSheet('color: ' // f_colour('2') // ';')
  enddo
  ! the user directory of the config tab
  call ftsk_get_task_directory(dir)
  call dir_edit%setText(trim(dir))
  filling = .false.

end subroutine s_refresh


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_area(a, tasks, archived)

! ==== Description
!! Shows tasks in list a, one row each (as many as the list has rows). In
!! the archive the tick boxes are ticked and cannot be changed. The row of
!! the selected task has a stronger background. Unused rows are
!! hidden, and so is the whole list if it is empty.

! ==== Declarations
  integer            , intent(in)  :: a        !! list
  type(ftsk_typ_task), intent(in)  :: tasks(:) !! the tasks
  logical            , intent(in)  :: archived !! finished tasks?
  type(task_row)     , pointer     :: r        !! a row
  integer                          :: i, n     !! loop index, rows used
  character(len=:)   , allocatable :: style    !! style sheet of a card

! ==== Instructions
  ! rows 1 to n show a task, the other rows are hidden
  n = min(size(tasks), area_cap(a))
  do i = 1, area_cap(a)
    r => area(a)%rows(i)
    if (i .le. n) then
      r%id = tasks(i)%id
      call s_fill_card(r, tasks(i), archived)
      call r%tick%setChecked(archived)
      call r%tick%setEnabled(.not. archived)
      ! card look: border, round corners and a shaded background
      style = 'QPushButton { border: 1px solid ' // f_colour('2') // &
              '; border-radius: 6px; padding: 3px;'
      if (a .ge. a_cal) style = style(1:len(style)-4) // '1px;'
      ! the selected task has the stronger background
      if ((a .eq. a_list .and. tasks(i)%id .eq. sel_id) .or. &
          (a .ge. a_cal .and. tasks(i)%id .eq. cal_sel)) then
        style = style // ' background-color: ' // card_sel // ';'
      else
        style = style // ' background-color: ' // card_bg // ';'
      endif
      call r%label%setStyleSheet(style // ' }')
      call r%holder%show()
    else
      ! unused row: forget its task and hide it
      r%id = 0
      call r%holder%hide()
    endif
  enddo
  area(a)%shown = n
  call area(a)%box%setVisible(n .gt. 0)

end subroutine s_fill_area


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_dashboard()

! ==== Description
!! The dashboard of `ftsk` without arguments: the counts of open, overdue
!! and due-today tasks, then in the left column the overdue tasks (by due
!! date), the tasks due today (by priority) and those due in the next
!! seven days (the five with the best score, and how many more there
!! are); in the right column the other tasks (no due date or later than
!! that: the same).

! ==== Declarations
  type(ftsk_typ_task) , allocatable :: found(:)   !! query result
  type(ftsk_typ_task) , allocatable :: up(:)      !! due this week
  type(ftsk_typ_task) , allocatable :: undated(:) !! other tasks
  type(ftsk_typ_query)              :: q          !! query
  integer(ftsk_i4)                  :: today(3)   !! today
  integer                           :: i          !! loop index
  integer                           :: nover      !! overdue tasks
  integer                           :: ntoday     !! tasks due today
  character(len=:)    , allocatable :: head       !! heading
  character(len=:)    , allocatable :: over       !! overdue count
  character(len=*)    , parameter   :: sep = &    !! divider in the title
    '&nbsp;&nbsp;&nbsp;|&nbsp;&nbsp;&nbsp;'

! ==== Instructions

! ---- nothing to show

  call ftsk_today(today)
  head = ftsk_num2abb(today_number) // ' ' // &
         ftsk_date2str(today)
  if (size(all_tasks) .eq. 0) then
    call dash_head%setText(head)
    call dash_note%setText('No open tasks. Add one in the Tasks tab.')
    call dash_note%show()
    ! empty lists hide themselves
    allocate(found(0))
    call s_fill_area(a_over, found, .false.)
    call s_fill_area(a_today, found, .false.)
    call s_fill_area(a_up, found, .false.)
    call s_fill_area(a_none, found, .false.)
    call area(a_up)%title%setText('UPCOMING (THIS WEEK)')
    call area(a_none)%title%setText('OTHER')
    return
  endif

! ---- counts for the heading

  nover = 0
  ntoday = 0
  do i = 1, size(all_tasks)
    if (ftsk_is_overdue(all_tasks(i), today_number)) nover = nover + 1
    if (ftsk_date2key(all_tasks(i)%date_d) .eq. 0) cycle
    if (ftsk_date2num(all_tasks(i)%date_d) .eq. today_number) then
      ntoday = ntoday + 1
    endif
  enddo
  ! the word overdue is red only if there are overdue tasks
  over = 'overdue: ' // f_int2str(nover)
  if (nover .gt. 0) then
    over = '<span style="color:' // f_colour('35') // '">' // over // &
           '</span>'
  else
    over = '<span>' // over // '</span>'
  endif
  ! the title: the date, then the counts
  call dash_head%setText(head // sep // 'open: ' // &
    f_int2str(size(all_tasks)) // sep // over // sep // 'due today: ' // &
    f_int2str(ntoday))

! ---- overdue and due today

  ! ftsk filters and sorts: overdue by date, today by priority
  q%sort = 'due'
  q%due = 'overdue'
  call ftsk_query_tasks(all_tasks, q, found)
  call s_fill_area(a_over, found, .false.)
  q%due = 'today'
  q%sort = 'pr'
  call ftsk_query_tasks(all_tasks, q, found)
  call s_fill_area(a_today, found, .false.)

! ---- due this week: the next seven days after today, the best by score

  q = ftsk_typ_query()
  q%sort = 'score'
  call ftsk_query_tasks(all_tasks, q, found)
  ! keep the days 1 to 7 after today (today has its own list)
  allocate(up(0))
  do i = 1, size(found)
    if (ftsk_date2key(found(i)%date_d) .eq. 0) cycle
    if (ftsk_date2num(found(i)%date_d) .le. today_number) cycle
    if (ftsk_date2num(found(i)%date_d) .gt. today_number + 7) cycle
    up = [up, found(i)]
  enddo
  call s_fill_area(a_up, up, .false.)
  head = 'UPCOMING (THIS WEEK)'
  if (size(up) .gt. area_cap(a_up)) then
    head = head // ' (+' // f_int2str(size(up) - area_cap(a_up)) // &
           ' MORE)'
  endif
  call area(a_up)%title%setText(head)

! ---- other: no due date or later than a week, the best by score

  q%sort = 'score'
  call ftsk_query_tasks(all_tasks, q, found)
  ! keep what the lists above do not show; the list shows the first rows
  allocate(undated(0))
  do i = 1, size(found)
    if (ftsk_date2key(found(i)%date_d) .ne. 0) then
      if (ftsk_date2num(found(i)%date_d) .le. today_number + 7) cycle
    endif
    undated = [undated, found(i)]
  enddo
  call s_fill_area(a_none, undated, .false.)
  ! the heading says how many tasks do not fit
  head = 'OTHER'
  if (size(undated) .gt. area_cap(a_none)) then
    head = head // ' (+' // f_int2str(size(undated) - area_cap(a_none)) // &
           ' MORE)'
  endif
  call area(a_none)%title%setText(head)
  ! a note if the left column is empty
  call dash_note%setText('Nothing due this week.')
  call dash_note%setVisible(nover + ntoday + size(up) .eq. 0)

end subroutine s_fill_dashboard


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_list()

! ==== Description
!! The tasks tab: the open tasks with the filter and sort, or the archive
!! (the filter and the sort apply to both), then the details of the
!! selected task.

! ==== Declarations
  character(len=:), allocatable :: text  !! the count
  integer                       :: i     !! loop index
  logical                       :: found !! selected one listed?

! ==== Instructions

! ---- the tasks (open or archived, filtered and sorted)

  if (show_archive) then
    call ftsk_query_tasks(arch_tasks, query, view)
  else
    call ftsk_query_tasks(all_tasks, query, view)
  endif

! ---- the sort box shows the sort of the query

  do i = 1, size(sort_key)
    if (trim(sort_key(i)) .eq. trim(query%sort)) then
      call sort_box%setCurrentIndex(i - 1)
    endif
  enddo

! ---- the selected task must still exist

  found = .false.
  do i = 1, size(view)
    if (view(i)%id .eq. sel_id) found = .true.
  enddo
  if (.not. found) sel_id = 0
  call s_fill_area(a_list, view, show_archive)

  ! the headings of the columns follow the list (the archive has fewer)
  call col_head(3)%setText(trim(merge('FINISHED', 'DUE     ', show_archive)))
  do i = 4, 6
    call col_head(i)%setVisible(.not. show_archive)
  enddo

! ---- the count and the details

  text = f_int2str(size(view))
  if (show_archive) then
    text = text // ' archived tasks'
  else
    text = text // ' open tasks'
  endif
  if (size(view) .gt. area_cap(a_list)) then
    text = text // ' (first ' // f_int2str(area_cap(a_list)) // ' shown)'
  endif
  ! an active filter is shown next to the count
  if (len_trim(filter_edit%text()) .gt. 0) then
    text = text // '   filter: ' // trim(filter_edit%text())
  endif
  call list_info%setText(text)
  ! the details come with their heading, only if a task is selected
  call detail%setText(f_detail_text(view, sel_id, show_archive))
  if (sel_id .ne. 0) then
    call det_head(1)%show()
  else
    call det_head(1)%hide()
  endif
  ! the edit bar is for open tasks only
  call edit_box%setVisible(.not. show_archive)
  ! the line shows the selected task; the label and buttons say what Enter does
  if (sel_id .ne. 0 .and. .not. show_archive) then
    call line_label%setText('Modify task:')
    call btn_save%setText('Save')
    call btn_save%setToolTip('Save the changes to the selected task (Enter)')
    do i = 1, size(view)
      if (view(i)%id .eq. sel_id) then
        call line_edit%setText(ftsk_task_line(view(i)))
      endif
    enddo
  else
    call line_label%setText('New task:')
    call btn_save%setText('Add')
    call btn_save%setToolTip('Create a task from the line (Enter)')
  endif
  ! buttons that need a selected task are greyed out without one
  call btn_new%setEnabled(sel_id .ne. 0)
  call btn_delete%setEnabled(sel_id .ne. 0)
  call btn_adel%setEnabled(sel_id .ne. 0)
  call arch_box%setVisible(show_archive)

end subroutine s_fill_list


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_detail_text(tasks, id, archived) result(text)

! ==== Description
!! The details of the selected task as rich text, one field per line (the
!! name of the field in cyan, as in the tui): task, id,
!! priority, scope, due, progress (or finished, in the archive), repeat,
!! tag, created and note.

! ==== Declarations
  type(ftsk_typ_task), intent(in)  :: tasks(:) !! the listed tasks
  integer(ftsk_i4)   , intent(in)  :: id       !! the selected one
  logical            , intent(in)  :: archived !! finished tasks?
  character(len=:)   , allocatable :: text     !! the lines
  character(len=:)   , allocatable :: val      !! one value
  character(len=:)   , allocatable :: label    !! a due-date word
  type(ftsk_typ_task)              :: task     !! the selected task
  integer                          :: i        !! loop index

! ==== Instructions
  ! find the selected task, or say what to do
  text = ''
  do i = 1, size(tasks)
    if (tasks(i)%id .eq. id) task = tasks(i)
  enddo
  if (id .eq. 0) then
    text = 'Select a task to see its details.'
    return
  endif

! ---- name, id, priority, scope

  text = f_field('task', trim(task%name)) // &
         f_field('id', f_int2str(task%id))
  val = '-'
  if (task%priority .gt. 0) val = f_int2str(task%priority)
  text = text // f_field('priority', val)
  val = '-'
  if (task%scope .gt. 0) val = f_int2str(task%scope)
  text = text // f_field('scope', val)

! ---- due date (with the word for it and the time), progress or finish

  val = '-'
  if (ftsk_date2key(task%date_d) .ne. 0) then
    val = ftsk_date2str(task%date_d)
    if (task%time .ge. 0) val = val // ' ' // ftsk_time2str(task%time)
    label = trim(ftsk_due_label(task, today_number))
    if (label .ne. ftsk_date2str(task%date_d)) then
      val = val // ' (' // label // ')'
    endif
  endif
  text = text // f_field('due', val)
  ! open tasks show the progress, archived ones the day of finishing
  if (archived) then
    val = '-'
    if (ftsk_date2key(task%date_f) .ne. 0) val = ftsk_date2str(task%date_f)
    text = text // f_field('finished', val)
  else
    text = text // f_field('progress', f_int2str(task%progress) // '%')
  endif

! ---- repeat, tags, created, note

  val = '-'
  if (len_trim(task%repeat) .gt. 0) val = trim(task%repeat)
  text = text // f_field('repeat', val)
  val = ''
  ! all tags in one comma separated text
  do i = 1, ftsk_max_tag
    if (len_trim(task%tags(i)) .eq. 0) cycle
    if (len(val) .gt. 0) val = val // ', '
    val = val // trim(task%tags(i))
  enddo
  if (len(val) .eq. 0) val = '-'
  text = text // f_field('tag', val)
  val = '-'
  if (ftsk_date2key(task%date_i) .ne. 0) val = ftsk_date2str(task%date_i)
  text = text // f_field('created', val)
  val = trim(task%note)
  if (len(val) .eq. 0) val = '-'
  text = text // f_field('note', val)

end function f_detail_text


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_field(key, val) result(html)

! ==== Description
!! One line of the details: the name of the field in cyan, then its value.

! ==== Declarations
  character(len=*), intent(in)  :: key  !! name of the field
  character(len=*), intent(in)  :: val  !! its value
  character(len=:), allocatable :: html !! the rich text

! ==== Instructions
  html = '<span style="color:' // f_colour('36') // '">' // key // &
         ':</span> ' // f_esc(val) // '<br>'

end function f_field


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_calendar()

! ==== Description
!! The calendar: the month of the selected date as a grid (days with open
!! tasks are bold yellow, today has a frame, the selected day is
!! highlighted), the title, and the open tasks due on the selected day in
!! 12 time slots of 2 hours (00:00 at the top), those without a time first.

! ==== Declarations
  type(ftsk_typ_query)              :: day_query !! tasks due on one day
  type(ftsk_typ_task) , allocatable :: found(:)  !! the tasks of one day
  integer(ftsk_i4)                  :: date(3)   !! the selected date
  integer(ftsk_i4)                  :: first_num !! day number of the 1st
  integer                           :: first     !! weekday of the 1st
  integer                           :: ndays     !! days in the month
  integer                           :: k, d      !! cell, day of the month
  integer                           :: h, n, m   !! hour, tasks, sort index
  type(ftsk_typ_task)               :: swap      !! task being sorted in
  type(ftsk_typ_task) , allocatable :: slot(:)   !! the tasks of one hour
  logical                           :: has       !! the day has tasks?

! ==== Instructions

! ---- the month

  date = ftsk_num2date(cal_day)
  first_num = ftsk_date2num([date(1), date(2), 1_ftsk_i4])
  first = ftsk_weekday(first_num)
  ndays = ftsk_days_in_month(date(1), date(2))
  call cal_title%setText(trim(month_name(date(2))) // ' ' // &
                         f_int2str(date(1)))

! ---- the grid: six weeks, the days outside the month are empty

  ! one button per cell: day number = cell - weekday of the 1st + 1
  do k = 1, 42
    d = k - first + 1
    if (d .lt. 1 .or. d .gt. ndays) then
      call day_btn(k)%setText('')
      call day_btn(k)%setEnabled(.false.)
      call day_btn(k)%setStyleSheet('QPushButton { border: none; }')
      cycle
    endif
    ! days with open tasks are marked (the tasks are asked from ftsk)
    day_query%due = 'date'
    day_query%date_d = [date(1), date(2), int(d, ftsk_i4)]
    call ftsk_query_tasks(all_tasks, day_query, found)
    has = size(found) .gt. 0
    call day_btn(k)%setText(f_int2str(d))
    call day_btn(k)%setEnabled(.true.)
    call day_btn(k)%setStyleSheet(f_day_style(has, &
      first_num + d - 1 .eq. today_number, d .eq. date(3)))
  enddo

! ---- the tasks of the selected day

  day_query%date_d = date
  call ftsk_query_tasks(all_tasks, day_query, cal_view)
  call cal_info%setText(f_upper(ftsk_num2abb(cal_day) // ' ' // &
    ftsk_date2str(date) // ': ' // f_int2str(size(cal_view)) // ' open'))
  ! forget the selected task if it is not on this day
  has = .false.
  do k = 1, size(cal_view)
    if (cal_view(k)%id .eq. cal_sel) has = .true.
  enddo
  if (.not. has) cal_sel = 0
  ! insertion sort by time (all-day tasks have time -1 and come first)
  do k = 2, size(cal_view)
    swap = cal_view(k)
    m = k - 1
    do while (m .ge. 1)
      if (cal_view(m)%time .le. swap%time) exit
      cal_view(m + 1) = cal_view(m)
      m = m - 1
    enddo
    cal_view(m + 1) = swap
  enddo
  ! slot h: -1 is all day, 0 to 11 are the 2-hour slots; collect its tasks
  do h = -1, 11
    n = 0
    do k = 1, size(cal_view)
      if (f_slot(cal_view(k)) .eq. h) n = n + 1
    enddo
    allocate(slot(n))
    n = 0
    do k = 1, size(cal_view)
      if (f_slot(cal_view(k)) .ne. h) cycle
      n = n + 1
      slot(n) = cal_view(k)
    enddo
    call s_fill_area(a_cal + 1 + h, slot, .false.)
    deallocate(slot)
  enddo
  call cal_detail%setText(f_detail_text(cal_view, cal_sel, .false.))
  if (cal_sel .ne. 0) then
    call det_head(2)%show()
  else
    call det_head(2)%hide()
  endif

end subroutine s_fill_calendar


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_day_style(has, is_today, selected) result(style)

! ==== Description
!! The style sheet of a day button.

! ==== Declarations
  logical         , intent(in)  :: has      !! open tasks on the day?
  logical         , intent(in)  :: is_today !! is it today?
  logical         , intent(in)  :: selected !! is it the selected date?
  character(len=:), allocatable :: style    !! the style sheet

! ==== Instructions
  style = 'QPushButton { padding: 2px; border: 1px solid transparent;'
  ! bold yellow: open tasks; frame: today; theme colour: selected day
  if (has) style = style // ' color: #c9a227; font-weight: bold;'
  if (is_today) style = style // ' border: 1px solid palette(mid);'
  if (selected) then
    style = style // ' ' // trim(sty_sel) // ';'
  endif
  style = style // ' }'

end function f_day_style


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_slot(task) result(h)

! ==== Description
!! The 2 hour slot of the time of day of a task (0 for 00:00 to 01:59 up
!! to 11 for 22:00 to 23:59), -1 if it has none.

! ==== Declarations
  type(ftsk_typ_task), intent(in) :: task !! the task
  integer                         :: h    !! the hour

! ==== Instructions
  h = -1
  if (task%time .ge. 0) h = task%time/200

end function f_slot


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_hour_label(text) result(lab)

! ==== Description
!! The label of an hour (or of "all day") at the left of a time slot.

! ==== Declarations
  character(len=*), intent(in) :: text !! the text
  type(QLabel)                 :: lab  !! the label

! ==== Instructions
  lab = QLabel(text)
  call lab%setFixedWidth(60)
  call lab%setMinimumHeight(30)
  call lab%setAlignment(ior(Qt_AlignTop, Qt_AlignLeft))

end function f_hour_label


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_columns(r, task, archived)

! ==== Description
!! The columns of a card in the tasks tab after the due date: time,
!! progress (not when 0 or finished), repeat and tags (cyan). A finished
!! task has only the tags: time, progress and repeat are hidden, and so are
!! their headings.

! ==== Declarations
  type(task_row)     , intent(inout) :: r        !! the card
  type(ftsk_typ_task), intent(in)    :: task     !! the task
  logical            , intent(in)    :: archived !! finished task?
  character(len=:)   , allocatable   :: tags     !! the tags
  character(len=4)                   :: tim      !! time of day
  integer                            :: i        !! loop index

! ==== Instructions

! ---- tags in one text, separated by a space

  tags = ''
  do i = 1, ftsk_max_tag
    if (len_trim(task%tags(i)) .eq. 0) cycle
    tags = tags // ' ' // trim(task%tags(i))
  enddo
  call r%tags%setText(trim(adjustl(tags)))
  call r%tags%setStyleSheet('color: ' // col_cyan)

! ---- time, progress and repeat (blank when not set)

  call r%tim%setText('')
  call r%prog%setText('')
  call r%rep%setText(trim(task%repeat))
  if (task%time .ge. 0) then
    tim = ftsk_time2str(task%time)
    call r%tim%setText(tim(1:2) // ':' // tim(3:4))
  endif
  if (task%progress .gt. 0 .and. task%progress .lt. 100) then
    call r%prog%setText(f_int2str(task%progress) // '%')
  endif
  call r%tim%setStyleSheet('color: ' // f_colour('2'))
  call r%prog%setStyleSheet('color: ' // f_colour('2'))
  call r%rep%setStyleSheet('color: ' // f_colour('2'))

! ---- a finished task: no time, progress and repeat

  call r%tim%setVisible(.not. archived)
  call r%prog%setVisible(.not. archived)
  call r%rep%setVisible(.not. archived)

end subroutine s_fill_columns


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_fill_card(r, task, archived)

! ==== Description
!! Fills a card: dots (room for three, so that the names line up), the
!! name and the due date in brackets. The number of dots is the scope (none
!! counts as 1), their colour is the priority (1 magenta, 2 yellow, 3 and
!! none dim). The due date is coloured like the tui does: overdue and today
!! magenta, the next two days yellow, later dim.

! ==== Declarations
  type(task_row)     , intent(inout) :: r        !! the card
  type(ftsk_typ_task), intent(in)    :: task     !! the task
  logical            , intent(in)    :: archived !! finished task?
  character(len=:)   , allocatable   :: due      !! text of the due label
  character(len=2)                   :: code     !! colour code
  integer                            :: days     !! days until due

! ==== Instructions

! ---- name and due date

  call r%text%setText(trim(task%name))
  call r%due%setText('')
  if (archived) then
    due = '(done ' // ftsk_date2str(task%date_f) // ')'
    ! the tasks tab has a column for it, without brackets
    if (r%ref%area .eq. a_list) due = ftsk_date2str(task%date_f)
    call r%due%setText(due)
    call r%due%setStyleSheet('color: ' // f_colour('2'))
  elseif (ftsk_date2key(task%date_d) .ne. 0) then
    ! colour by urgency: overdue or today red, within two days yellow, else dim
    days = ftsk_date2num(task%date_d) - today_number
    code = '2'
    if (days .le. 0) code = '35'
    if (days .gt. 0 .and. days .le. 2) code = '33'
    ! calendar cards show only the time, the day is already the heading
    if (r%ref%area .ge. a_cal) then
      due = ''
      if (task%time .ge. 0) then
        due = ftsk_time2str(task%time)
        due = '(' // due(1:2) // ':' // due(3:4) // ')'
      endif
    elseif (r%ref%area .eq. a_list) then
      ! tasks tab: only the day (the time has a column of its own)
      due = trim(ftsk_due_label(task, today_number))
    else
      due = trim(ftsk_due_label(task, today_number))
      if (task%time .ge. 0) due = due // ' ' // ftsk_time2str(task%time)
      due = '(' // due // ')'
    endif
    call r%due%setText(due)
    call r%due%setStyleSheet('color: ' // f_colour(trim(code)))
  endif

! ---- tasks tab: time, progress, repeat and tags in columns

  if (r%ref%area .eq. a_list) call s_fill_columns(r, task, archived)

! ---- dots: scope as number, priority as colour

  ! priority 1 red, 2 yellow, otherwise dim; the dots show the scope
  select case (task%priority)
  case (1); code = '35'
  case (2); code = '33'
  case default; code = '2'
  end select
  call r%dots%setText(repeat(dot, max(task%scope, 1)))
  call r%dots%setStyleSheet('color: ' // f_colour(trim(code)))

end subroutine s_fill_card


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_make_colours(pal)

! ==== Description
!! Makes the colours of the cards from the window colour of the Qt theme:
!! a little darker on a light theme, a little lighter on a dark theme. The
!! selected card is a little further away from the window colour.

! ==== Declarations
  type(QPalette), intent(in) :: pal   !! colours of the Qt theme
  type(QColor)               :: win   !! window colour
  integer                    :: tint  !! percent for a card
  integer                    :: tint2 !! percent for the selected card

! ==== Instructions
  win = pal%color(QPalette_Window)
  ! cards are a little darker than the window (lighter in a dark theme)
  tint = 5
  tint2 = 11
  if (dark) tint = 7
  if (dark) tint2 = 14
  card_bg = f_shade(win, tint)
  card_sel = f_shade(win, tint2)

end subroutine s_make_colours


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_shade(col, percent) result(hex)

! ==== Description
!! A colour moved by a percentage towards black (light theme) or towards
!! white (dark theme), as #rrggbb.

! ==== Declarations
  type(QColor)    , intent(in) :: col     !! the colour
  integer         , intent(in) :: percent !! how far to move it
  character(len=7)             :: hex     !! #rrggbb
  integer                      :: c(3)    !! red, green, blue

! ==== Instructions
  c = [col%r, col%g, col%b]
  ! dark theme: towards white, light theme: towards black
  if (dark) then
    c = c + (255 - c)*percent/100
  else
    c = c - c*percent/100
  endif
  write(hex, '(A,3Z2.2)') '#', c

end function f_shade


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_logo_svg() result(svg)

! ==== Description
!! The logo of ftsk as SVG text (the same as media/FTSK_icon.svg).

! ==== Declarations
  character(len=:), allocatable :: svg !! the SVG text

! ==== Instructions
  svg = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" ' // &
    'viewBox="0 0 43.6744 43.673878">' // &
    '<g transform="translate(-95.181499,-113.98758)">' // &
    '<path style="fill:#734f96;stroke:#999999;stroke-width:1" ' // &
    'd="m 103.61796,114.48759 c -4.396858,0 ' // &
    '-7.936462,3.5396 -7.936462,7.93646 V 149.225 c ' // &
    '0,4.39686 3.539604,7.93647 7.936462,7.93647 h ' // &
    '11.78223 c 0.85505,-1.51814 3.04148,-6.16483 ' // &
    '2.47479,-13.17594 -0.54612,-6.75667 ' // &
    '-6.39273,-17.97424 -0.33022,-21.57491 ' // &
    '5.28005,-3.13595 7.63676,0.51108 8.84339,2.32647 ' // &
    '0.71728,1.07914 2.43619,0.32509 4.50929,3.13262 ' // &
    '-4.05004,-1.07131 -7.72601,1.17479 ' // &
    '-6.11901,7.44193 2.01111,8.95298 9.41884,9.9572 ' // &
    '13.57747,10.54096 v -23.42855 c 0,-4.39686 ' // &
    '-3.54012,-7.93646 -7.93699,-7.93646 z"/>' // &
    '<ellipse style="fill:#734f96" cx="120.89187" cy="125.28642" ' // &
    'rx="1.4688635" ry="1.3586987"/>' // &
    '</g></svg>'

end function f_logo_svg


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_esc(text) result(html)

! ==== Description
!! Text for rich text: &, < and > written as codes.

! ==== Declarations
  character(len=*), intent(in)  :: text !! the text
  character(len=:), allocatable :: html !! the rich text
  integer                       :: i    !! loop index

! ==== Instructions
  html = ''
  ! the details are rich text, so & < > must be escaped
  do i = 1, len(text)
    select case (text(i:i))
    case ('&'); html = html // '&amp;'
    case ('<'); html = html // '&lt;'
    case ('>'); html = html // '&gt;'
    case default; html = html // text(i:i)
    end select
  enddo

end function f_esc


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_colour(code) result(col)

! ==== Description
!! The colour for a terminal colour code (2 dim, 33 yellow, 35 red, 36
!! cyan): from the theme (see s_theme_colours), as #rrggbb.

! ==== Declarations
  character(len=*), intent(in) :: code !! the code without ESC [ and m
  character(len=7)             :: col  !! #rrggbb

! ==== Instructions
  select case (code)
  case ('2')
    col = col_dim
  case ('33')
    col = col_yellow
  case ('35')
    col = col_red
  case ('36')
    col = col_cyan
  case default
    col = merge('#dcdccc', '#222222', dark)
  end select

end function f_colour


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_theme_colours()

! ==== Description
!! Sets the colours of the text: the dim, yellow, red and cyan of the
!! current theme (the same themes as in the tui) or, if the colours are
!! set to "ansi" (the Qt theme entry of the Config tab), built-in colours
!! that suit a light or a dark Qt theme. A theme also gives the colours of
!! the dashboard headings and of the selected day of the calendar (the
!! banner, title and selection colours of the tui, with the text colour
!! of the theme); the Qt theme entry keeps the Qt look.

! ==== Declarations
  character(len=16) :: scheme !! "ansi" or "palette"
  character(len=7)  :: fg     !! text colour of the accents

! ==== Instructions
  call ftsk_get_colors(scheme)
  ! colours of the theme (with a fallback if a key is missing)
  if (trim(scheme) .eq. 'palette') then
    col_dim = f_hex(ftsk_theme_code('dim', '8f8f8f'))
    col_yellow = f_hex(ftsk_theme_code('yellow', 'f5dc96'))
    col_red = f_hex(ftsk_theme_code('red', 'e67d78'))
    col_cyan = f_hex(ftsk_theme_code('cyan', '8cd0d3'))
    fg = f_hex(ftsk_theme_code('fg', 'dcdccc'))
    sty_head = 'background-color: ' // &
      f_hex(ftsk_theme_code('bg_banner', '5c7a7a')) // '; color: ' // fg
    sty_cols = 'background-color: ' // &
      f_hex(ftsk_theme_code('bg_head', '3a3f47')) // '; color: ' // fg
    sty_sel = 'background-color: ' // &
      f_hex(ftsk_theme_code('bg_sel', '5c7a7a')) // '; color: ' // fg
  else
    ! system colours: fixed colours that suit a light or a dark theme
    col_dim = merge('#8f8f8f', '#7a7a7a', dark)
    col_yellow = merge('#f5dc96', '#a67c00', dark)
    col_red = merge('#e67d78', '#c0392b', dark)
    col_cyan = merge('#8cd0d3', '#007b83', dark)
    sty_head = ''
    sty_cols = ''
    sty_sel = 'background-color: palette(highlight); ' // &
              'color: palette(highlighted-text)'
  endif

end subroutine s_theme_colours


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_hex(code) result(hex)

! ==== Description
!! The colour of a terminal code of ftsk_theme_code (ESC[38;2;RRR;GGG;BBBm,
!! always 19 characters) as #rrggbb.

! ==== Declarations
  character(len=*), intent(in) :: code !! the terminal code
  character(len=7)             :: hex  !! #rrggbb
  integer                      :: c(3) !! red, green, blue

! ==== Instructions
  ! the code is ESC[38;2;RRR;GGG;BBBm: read the three numbers
  read(code(8:10), '(I3)') c(1)
  read(code(12:14), '(I3)') c(2)
  read(code(16:18), '(I3)') c(3)
  write(hex, '(A,3Z2.2)') '#', c

end function f_hex


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_upper(text) result(up)

! ==== Description
!! The text in capitals (the headings are written in capitals).

! ==== Declarations
  character(len=*)        , intent(in) :: text !! the text
  character(len=len(text))             :: up   !! the capitals
  integer                              :: i    !! loop index

! ==== Instructions
  up = text
  do i = 1, len(up)
    if (up(i:i) .ge. 'a' .and. up(i:i) .le. 'z') then
      up(i:i) = achar(iachar(up(i:i)) - 32)
    endif
  enddo

end function f_upper


! ==================================================================== !
! -------------------------------------------------------------------- !
function f_int2str(n) result(text)

! ==== Description
!! A whole number as text without spaces.

! ==== Declarations
  integer          , intent(in)  :: n    !! the number
  character(len=:) , allocatable :: text !! the text
  character(len=16)              :: buf  !! work space

! ==== Instructions
  write(buf,'(I0)') n
  text = trim(buf)

end function f_int2str


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine s_message(text)

! ==== Description
!! Shows a message in the status bar for a few seconds.

! ==== Declarations
  character(len=*), intent(in) :: text !! the message

! ==== Instructions
  call status_bar%showMessage(text, 6000)

end subroutine s_message


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_tick(checked, data)

! ==== Description
!! A tick box was changed. Ticking finishes the task of that row (it moves
!! to the archive, a repeating task is created again); the lists are
!! filled again.

! ==== Declarations
  logical         , intent(in)              :: checked  !! new state
  class(*)        , intent(inout), optional :: data     !! the row
  integer(ftsk_i4)                          :: id, next !! task, new repeat

! ==== Instructions
  if (filling .or. .not. checked) return
  select type (ref => data)
  type is (row_ref)
    id = area(ref%area)%rows(ref%idx)%id
    if (id .le. 0) return
    ! finishing a repeating task creates the next one (next > 0)
    call ftsk_finish_task(id, next)
    if (next .gt. 0) then
      call s_message('Finished task ' // f_int2str(id) // &
                     '. Next one: task ' // f_int2str(next) // '.')
    else
      call s_message('Finished task ' // f_int2str(id) // '.')
    endif
    ! a finished task can no longer be selected
    if (sel_id .eq. id) sel_id = 0
    if (cal_sel .eq. id) cal_sel = 0
    call s_refresh()
  end select

end subroutine on_tick


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_dash_add(data)

! ==== Description
!! Enter in the task line of the dashboard, or its Add button: creates a
!! task from the line, as in the tasks tab.

! ==== Declarations
  class(*)          , intent(inout), optional :: data   !! not used
  character(len=300)                          :: msg    !! reason if wrong
  character(len=:)  , allocatable             :: line   !! the line
  integer(ftsk_i4)                            :: id     !! the new task
  integer                                     :: status !! 0 = ok

! ==== Instructions
  line = trim(adjustl(dash_edit%text()))
  if (len(line) .eq. 0) return
  ! ftsk reads the words of the line; msg says what is wrong
  call ftsk_add_task(line, id, status, msg)
  if (status .ne. 0) then
    call s_message(trim(msg))
    return
  endif
  call dash_edit%setText('')
  call s_message('Created task ' // f_int2str(id) // '.')
  call s_refresh()

end subroutine on_dash_add


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_key(event, data)

! ==== Description
!! Up and down arrow in the tasks and calendar tabs: select the previous
!! or next task of the list or of the day (nothing selected: the first or
!! the last one). The sort box keeps its own arrows.

! ==== Declarations
  type(QKeyEvent), intent(in)              :: event !! the key
  class(*)       , intent(inout), optional :: data  !! not used
  integer                                  :: i, k  !! loop index, position
  integer                                  :: n     !! rows in the list

! ==== Instructions
  ! up and down only act in the tasks and calendar tabs
  if (tabs%currentIndex() .ne. 1 .and. tabs%currentIndex() .ne. 2) return
  if (sort_box%hasFocus()) return
  if (event%key() .ne. Qt_Key_Up .and. event%key() .ne. Qt_Key_Down) return
  if (tabs%currentIndex() .eq. 2) then
    call s_key_calendar(event)
    return
  endif
  n = min(size(view), area_cap(a_list))
  if (n .eq. 0) return

! ---- where is the selected task, and where does it go

  k = 0
  do i = 1, n
    if (view(i)%id .eq. sel_id) k = i
  enddo
  ! down: next task (stops at the end); up: previous, or the last if none
  if (event%key() .eq. Qt_Key_Down) then
    k = min(k + 1, n)
  elseif (k .eq. 0) then
    k = n
  else
    k = max(k - 1, 1)
  endif
  sel_id = view(k)%id
  call event%accept()
  call s_refresh()

! ---- keep the selected row in view

  call list_scroll%ensureVisible(0, (k - 1)*(area(a_list)%rows(1)%holder% &
                                 height() + 6) + 10)

end subroutine on_key


! ==== ================================================================ !
! ---- ---------------------------------------------------------------- !
subroutine s_key_calendar(event)

! ==== Description
!! Up and down arrow in the calendar tab: select the previous or next
!! task of the selected day (same order as the day view).

! ==== Declarations
  type(QKeyEvent), intent(in) :: event !! the key
  integer                     :: i, k  !! loop index, position
  integer                     :: n     !! tasks of the day

! ==== Instructions
  n = size(cal_view)
  if (n .eq. 0) return
  ! position of the selected task in the day
  k = 0
  do i = 1, n
    if (cal_view(i)%id .eq. cal_sel) k = i
  enddo
  ! down: next task (stops at the end); up: previous, or the last if none
  if (event%key() .eq. Qt_Key_Down) then
    k = min(k + 1, n)
  elseif (k .eq. 0) then
    k = n
  else
    k = max(k - 1, 1)
  endif
  cal_sel = cal_view(k)%id
  call event%accept()
  call s_refresh()

end subroutine s_key_calendar


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_pick(data)

! ==== Description
!! A task was clicked: select it and show its details (in the tasks tab
!! clicking the selected one again unselects it). The focus leaves the
!! sort box, so the arrow keys move in the list again.

! ==== Declarations
  class(*), intent(inout), optional :: data !! the row

! ==== Instructions
  select type (ref => data)
  type is (row_ref)
    ! calendar: select; tasks tab: select, or unselect when clicked again
    if (ref%area .ge. a_cal) then
      cal_sel = area(ref%area)%rows(ref%idx)%id
    elseif (sel_id .eq. area(ref%area)%rows(ref%idx)%id) then
      sel_id = 0
      call line_edit%setText('')
    else
      sel_id = area(ref%area)%rows(ref%idx)%id
    endif
    ! back to the window, so the arrow keys move in the list again
    call window%setFocus()
    call s_refresh()
  end select

end subroutine on_pick


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_mode(checked, data)

! ==== Description
!! The Archive radio button changed: show the open tasks or the archive.

! ==== Declarations
  logical , intent(in)              :: checked !! Archive is on?
  class(*), intent(inout), optional :: data    !! not used

! ==== Instructions
  if (filling) return
  show_archive = checked
  sel_id = 0
  call s_refresh()

end subroutine on_mode


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_sort(index, data)

! ==== Description
!! A sort order was chosen in the box: due, pr, tag or score (the same
!! as `s` in the tui).

! ==== Declarations
  integer , intent(in)              :: index !! chosen item (0-based)
  class(*), intent(inout), optional :: data  !! not used

! ==== Instructions
  if (filling) return
  if (index .lt. 0 .or. index .ge. size(sort_key)) return
  query%sort = trim(sort_key(index + 1))
  call s_message('Sorted by ' // trim(query%sort) // '.')
  call s_refresh()

end subroutine on_sort


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_filter(data)

! ==== Description
!! Enter in the filter field: reads the words (the same as `ftsk list`).
!! Empty or "none" clears the filter. The sort of the box stays unless
!! the words name one (sort:due).

! ==== Declarations
  class(*)            , intent(inout), optional :: data      !! not used
  type(ftsk_typ_query)                          :: new_query !! the query typed
  character(len=200)                            :: msg       !! reason if wrong
  character(len=:)    , allocatable             :: text      !! the words
  integer                                       :: status    !! 0 = ok

! ==== Instructions
  text = trim(adjustl(filter_edit%text()))
  ! the word none clears the filter
  if (ftsk_lower(text) .eq. 'none') then
    text = ''
    call filter_edit%setText('')
  endif
  ! ftsk reads the words (tag: pr: due: re: sort: and text)
  call ftsk_parse_query(text, new_query, status, msg)
  if (status .ne. 0) then
    call s_message(trim(msg))
    return
  endif
  ! keep the sort of the box unless the words name one
  if (index(text, 'sort:') .eq. 0) new_query%sort = query%sort
  query = new_query
  call s_refresh()

end subroutine on_filter


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_field(data)

! ==== Description
!! A keyword button was clicked: puts that keyword (pr: sc: due: tim:
!! prog: tag: re: note:) at the end of the task line, after a space. The
!! cursor goes to the line to type the value.

! ==== Declarations
  class(*)        , intent(inout), optional :: data !! the button
  character(len=:), allocatable             :: line !! the line

! ==== Instructions
  select type (ref => data)
  type is (row_ref)
      line = trim(line_edit%text())
    ! the keyword follows after a space
    if (len(line) .gt. 0) then
      if (line(len(line):len(line)) .ne. ' ') line = line // ' '
    endif
    call line_edit%setText(line // trim(field_kw(ref%idx)))
    call line_edit%setFocus()
  end select

end subroutine on_field


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_save(data)

! ==== Description
!! Enter in the task line, or the Add / Save button: with no task selected
!! it creates a task from the line (name and the words `pr:1 sc:2 due:fri
!! tim:1400 prog:50 tag:work re:1w note:text`); with a task selected it
!! applies the line to that task and saves it (words that are left out are
!! cleared, as in the tui).

! ==== Declarations
  class(*)           , intent(inout), optional :: data   !! not used
  type(ftsk_typ_task)                          :: task   !! the task to change
  character(len=300)                           :: msg    !! reason if wrong
  character(len=:)   , allocatable             :: line   !! the line
  integer(ftsk_i4)                             :: id     !! the new task
  integer                                      :: i      !! loop index
  integer                                      :: status !! 0 = ok

! ==== Instructions
  if (show_archive) return
  line = trim(adjustl(line_edit%text()))
  if (len(line) .eq. 0) return

! ---- no task selected: a new one

  if (sel_id .eq. 0) then
    call ftsk_add_task(line, id, status, msg)
    if (status .ne. 0) then
      call s_message(trim(msg))
      return
    endif
    call line_edit%setText('')
    call s_message('Created task ' // f_int2str(id) // '.')
    call s_refresh()
    return
  endif

! ---- a task selected: change it

  do i = 1, size(view)
    if (view(i)%id .eq. sel_id) task = view(i)
  enddo
  call ftsk_apply_line(line, task, status, msg)
  if (status .ne. 0) then
    call s_message(trim(msg))
    return
  endif
  call ftsk_save_task(task)
  call s_message('Updated task ' // f_int2str(task%id) // '.')
  call s_refresh()

end subroutine on_save


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_new(data)

! ==== Description
!! The New button: no task is selected any more, the line is empty and
!! ready for a new task.

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used

! ==== Instructions
  sel_id = 0
  call line_edit%setText('')
  call s_refresh()
  call line_edit%setFocus()

end subroutine on_new


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_delete(data)

! ==== Description
!! Deletes the selected task (open or archived) after a yes/no question.
!! No undo.

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used
  integer                           :: res  !! the answer

! ==== Instructions
  if (sel_id .eq. 0) return
  ! ask first: there is no undo
  res = QMessageBox_question('Delete task', 'Delete task ' // &
    f_int2str(sel_id) // '? There is no undo.', &
    ior(QMessageBox_Yes, QMessageBox_No), QMessageBox_No, window)
  if (res .ne. QMessageBox_Yes) return
  if (show_archive) then
    call ftsk_delete_archived(sel_id)
  else
    call ftsk_delete_task(sel_id)
  endif
  call s_message('Deleted task ' // f_int2str(sel_id) // '.')
  sel_id = 0
  call s_refresh()

end subroutine on_delete


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_clear(data)

! ==== Description
!! Deletes every archived task after a yes/no question. No undo.

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used
  integer                           :: res  !! the answer
  integer                           :: n    !! tasks deleted

! ==== Instructions
  ! ask first: there is no undo
  res = QMessageBox_question('Clear archive', &
    'Delete all archived tasks? There is no undo.', &
    ior(QMessageBox_Yes, QMessageBox_No), QMessageBox_No, window)
  if (res .ne. QMessageBox_Yes) return
  call ftsk_clear_archive(n)
  call s_message('Deleted ' // f_int2str(n) // ' archived tasks.')
  sel_id = 0
  call s_refresh()

end subroutine on_clear


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_day(data)

! ==== Description
!! A day of the calendar was clicked: select that date.

! ==== Declarations
  class(*)        , intent(inout), optional :: data    !! the cell
  integer(ftsk_i4)                          :: date(3) !! the date shown now
  integer(ftsk_i4)                          :: first   !! number of the 1st

! ==== Instructions
  select type (ref => data)
  type is (row_ref)
    date = ftsk_num2date(cal_day)
    first = ftsk_date2num([date(1), date(2), 1_ftsk_i4])
    ! button number to date: button 1 is the Monday of the week of the 1st
    cal_day = first + (ref%idx - ftsk_weekday(first))
    call s_refresh()
  end select

end subroutine on_day


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_prev(data)

! ==== Description
!! The calendar goes back one month (the same day, or the last one if the
!! month is shorter).

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used

! ==== Instructions
  cal_day = ftsk_date2num(ftsk_add_months(ftsk_num2date(cal_day), -1_ftsk_i4))
  call s_refresh()

end subroutine on_prev


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_next(data)

! ==== Description
!! The calendar goes forward one month.

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used

! ==== Instructions
  cal_day = ftsk_date2num(ftsk_add_months(ftsk_num2date(cal_day), 1_ftsk_i4))
  call s_refresh()

end subroutine on_next


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_now(data)

! ==== Description
!! The calendar goes to today.

! ==== Declarations
  class(*), intent(inout), optional :: data !! not used

! ==== Instructions
  cal_day = today_number
  call s_refresh()

end subroutine on_now


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_dir(data)

! ==== Description
!! Enter or the button in the config tab: uses the typed folder as the
!! user directory (saved in config.json; existing task files are not
!! moved).

! ==== Declarations
  class(*), intent(inout), optional :: data   !! not used
  integer                           :: status !! 0 = ok

! ==== Instructions
  ! ftsk checks the path and saves it in config.json
  call ftsk_set_task_directory(trim(adjustl(dir_edit%text())), status)
  if (status .ne. 0) then
    call s_message('Not a valid directory: use a full path ' // &
                   '(letters, digits, space and / . _ -).')
  else
    call s_message('User directory changed. ' // &
                   'Existing task files are not moved.')
  endif
  sel_id = 0
  call s_refresh()

end subroutine on_dir


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_theme(index, data)

! ==== Description
!! A theme was chosen in the config tab: the first entry is the Qt theme
!! (colours "ansi"), the others are the themes of ftsk (colours
!! "palette"). The choice is saved, so ftsk and ftsk-tui use it too.

! ==== Declarations
  integer , intent(in)              :: index  !! chosen item (0-based)
  class(*), intent(inout), optional :: data   !! not used
  integer                           :: status !! 0 = ok

! ==== Instructions
  if (filling .or. index .lt. 0) return
  ! entry 0 is System Colours, any other entry a colour theme
  if (index .eq. 0) then
    call ftsk_set_colors('ansi', status)
  else
    call ftsk_set_colors('palette', status)
    call ftsk_set_theme(trim(themes(index)), status)
  endif
  call s_theme_colours()
  call s_refresh()

end subroutine on_theme


! ==================================================================== !
! -------------------------------------------------------------------- !
subroutine on_tab(index, data)

! ==== Description
!! Another tab was opened: read the tasks again (they may have been
!! changed by `ftsk`).

! ==== Declarations
  integer , intent(in)              :: index !! the tab
  class(*), intent(inout), optional :: data  !! not used

! ==== Instructions
  ! the files may have changed meanwhile: read them again
  if (index .ge. 0 .and. .not. filling) call s_refresh()
  ! the tab bar must not keep the focus, or the arrow keys would change
  ! the tab instead of the selected task
  call window%setFocus()

end subroutine on_tab

end module ftsk_gui
