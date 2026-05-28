program ShimejiPN;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // Lazarus LCL interface (Cocoa on macOS)
  Forms,
  uTypes, uMain;

begin
  // Prevent the default LCL main form from showing.
  Application.ShowMainForm := False;
  Application.Initialize;
  Application.Title := 'ShimejiPN';

  // Create and run the application controller.
  AppController := TAppController.Create;
  try
    AppController.Run;
    Application.Run;
  finally
    AppController.Shutdown;
    AppController.Free;
    AppController := nil;
  end;
end.
