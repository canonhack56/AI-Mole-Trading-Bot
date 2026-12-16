@echo off
cd /d "%~dp0"
set /p AI_API_KEY=Paste your AI API key (or press Enter to skip the scanner): 
echo Open http://localhost:5000 in your browser
python server.py
pause
