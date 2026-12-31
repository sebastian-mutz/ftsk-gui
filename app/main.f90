program ftsk_gui_main

! |--------------------------------------------------------------------|
! | ftsk-gui - graphical interface for ftsk                            |
! |                                                                    |
! | license : MIT                                                      |
! | author  : Sebastian G. Mutz (sebastian@mutz.science)               |
! |--------------------------------------------------------------------|

  ! load modules
  use :: ftsk_gui, only: s_run_gui

  ! basic options
  implicit none

! ==== Instructions
  call s_run_gui()

end program ftsk_gui_main
