{$mode objfpc}{$H+}
unit uPlatformFactory;

// Platform factory: creates the correct environment and window implementations
// for the current OS (Mac dev vs Windows production).
// Mirrors Java's NativeFactory pattern.

interface

uses
  uEnvironment,
  uMascotWindow;

type
  TPlatformFactory = class
  public
    // Create the platform-specific environment.
    class function CreateEnvironment: TEnvironment;
    // Create a new platform-specific mascot window.
    class function CreateMascotWindow: TMascotWindow;
  end;

implementation

uses
  uTypes;

class function TPlatformFactory.CreateEnvironment: TEnvironment;
begin
{$IFDEF DARWIN}
  Result := TMacEnvironment.Create;
{$ELSE}
  // Windows implementation (TWinEnvironment) will be added in P1-J.
  // Fallback to Mac implementation for now to keep it compiling.
  Result := TMacEnvironment.Create;
{$ENDIF}
end;

class function TPlatformFactory.CreateMascotWindow: TMascotWindow;
begin
{$IFDEF DARWIN}
  Result := TMacMascotWindow.Create;
{$ELSE}
  // Windows: TWinMascotWindow will be added in P1-J.
  Result := TMacMascotWindow.Create;
{$ENDIF}
end;

end.
