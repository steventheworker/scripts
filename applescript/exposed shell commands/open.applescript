set txt to text returned of (display dialog "path:" default answer "") # path
if txt starts with "'" or txt starts with "\"" then
	log "already quoted"
else
	set txt to quoted form of txt
end if

-- display dialog (
do shell script ("open " & txt)
-- )
