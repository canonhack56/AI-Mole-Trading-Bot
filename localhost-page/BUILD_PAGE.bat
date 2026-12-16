@echo off
cd /d "%~dp0"
pip install -r requirements.txt
cd web
call npm install
call npm run build
echo.
echo Done. Now run START_PAGE.bat
pause
