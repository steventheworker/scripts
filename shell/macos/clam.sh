# clam w/o charger (also prevents u from having to sleep then move mouse to begin clamshell w/ charger (default behavior))
# you have 3 seconds to close your lid while sleep is disabled, then sleep re-enabled!
alias clam="sudo pmset disablesleep 1; sleep 3; sudo pmset disablesleep 0"

