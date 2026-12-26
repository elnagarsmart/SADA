from pathlib import Path
p = Path('SADA.iss')
s = p.read_text()
old = '#define MyAppVersion "0.1.0"'
new = '''; CI passes the real number: /DMyAppVersion=1.0.13, taken from pubspec.yaml.
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)

w = Path('.github/workflows/native-builds.yml')
t = w.read_text()
old = '''          $iscc = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\\ISCC.exe'
          if (!(Test-Path $iscc)) { choco install innosetup -y --no-progress }
          & $iscc "SADA.iss"'''
new = '''          $iscc = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\\ISCC.exe'
          if (!(Test-Path $iscc)) { choco install innosetup -y --no-progress }
          $version = (Select-String -Path pubspec.yaml -Pattern '^version: ([0-9.]+)').Matches[0].Groups[1].Value
          Write-Host "installer version: $version"
          & $iscc "/DMyAppVersion=$version" "SADA.iss"'''
assert old in t
t = t.replace(old, new, 1)
w.write_text(t)
print('ok')
