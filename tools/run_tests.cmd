@echo off
rem Run all headless tests; exit non-zero if any fails.
setlocal
set GODOT=%USERPROFILE%\tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe
set FAIL=0
for %%f in (test_judgment test_chart_load test_score test_unlock test_highway_math test_charts_all test_smoke test_flow) do (
  echo === %%f ===
  "%GODOT%" --headless --path "%~dp0.." res://tools/%%f.tscn
  if errorlevel 1 set FAIL=1
)
if "%FAIL%"=="1" (echo ALL_TESTS_FAIL & exit /b 1) else (echo ALL_TESTS_PASS & exit /b 0)