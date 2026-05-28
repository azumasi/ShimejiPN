{$mode objfpc}{$H+}
unit uEnvironment;

// Environment abstraction: screen bounds, work area, cursor position.
// Provides Floor/Wall/Ceiling border detection used by actions.
// TMacEnvironment is the development implementation for macOS.

interface

uses
  Classes, SysUtils, LCLType, Forms, Controls,
  uTypes;

type
  // Boundary type flags.
  TBorderKind = (bkFloor, bkCeiling, bkLeftWall, bkRightWall);

  // Represents a boundary line.
  TBorder = record
    Position: Integer;   // coordinate value (Y for floor/ceiling, X for wall)
    Kind:     TBorderKind;
  end;

  // Describes a rectangular area (screen, work area, etc.)
  TArea = class
  private
    FLeft, FTop, FRight, FBottom: Integer;
  public
    constructor Create(ALeft, ATop, ARight, ABottom: Integer);
    function Width: Integer;
    function Height: Integer;
    // Return the border on each edge.
    function FloorBorder: TBorder;
    function CeilingBorder: TBorder;
    function LeftBorder: TBorder;
    function RightBorder: TBorder;
    property Left:   Integer read FLeft;
    property Top:    Integer read FTop;
    property Right:  Integer read FRight;
    property Bottom: Integer read FBottom;
  end;

// Test whether an anchor position is "on" a border.
function BorderIsOn(const ABorder: TBorder; AAnchorX, AAnchorY: Integer): Boolean;

type
  // Abstract environment: updated once per tick by TManager.
  TEnvironment = class abstract
  protected
    FCursorX, FCursorY: Integer;
    FScreen:   TArea;
    FWorkArea: TArea;
    FActiveIE: TArea; // stub: other-window interaction area
  public
    constructor Create; virtual;
    destructor Destroy; override;
    // Called by TManager once per tick to refresh positions.
    procedure Tick; virtual; abstract;
    // True if the anchor is on the floor (bottom of work area).
    function IsOnFloor(AAnchorX, AAnchorY: Integer): Boolean;
    // True if the anchor is touching a side wall.
    function IsOnWall(AAnchorX, AAnchorY: Integer): Boolean;
    // True if the anchor is on the ceiling.
    function IsOnCeiling(AAnchorX, AAnchorY: Integer): Boolean;
    property CursorX:    Integer read FCursorX;
    property CursorY:    Integer read FCursorY;
    property ScreenArea: TArea   read FScreen;
    property WorkArea:   TArea   read FWorkArea;
    property ActiveIE:   TArea   read FActiveIE;
  end;

  // macOS development implementation.
  TMacEnvironment = class(TEnvironment)
  public
    constructor Create; override;
    procedure Tick; override;
  end;

implementation

// ---------------------------------------------------------------------------
// BorderIsOn
// ---------------------------------------------------------------------------

function BorderIsOn(const ABorder: TBorder; AAnchorX, AAnchorY: Integer): Boolean;
begin
  case ABorder.Kind of
    bkFloor:     Result := AAnchorY >= ABorder.Position;
    bkCeiling:   Result := AAnchorY <= ABorder.Position;
    bkLeftWall:  Result := AAnchorX <= ABorder.Position;
    bkRightWall: Result := AAnchorX >= ABorder.Position;
  else
    Result := False;
  end;
end;

// ---------------------------------------------------------------------------
// TArea
// ---------------------------------------------------------------------------

constructor TArea.Create(ALeft, ATop, ARight, ABottom: Integer);
begin
  inherited Create;
  FLeft   := ALeft;
  FTop    := ATop;
  FRight  := ARight;
  FBottom := ABottom;
end;

function TArea.Width: Integer;
begin
  Result := FRight - FLeft;
end;

function TArea.Height: Integer;
begin
  Result := FBottom - FTop;
end;

function TArea.FloorBorder: TBorder;
begin
  Result.Position := FBottom;
  Result.Kind     := bkFloor;
end;

function TArea.CeilingBorder: TBorder;
begin
  Result.Position := FTop;
  Result.Kind     := bkCeiling;
end;

function TArea.LeftBorder: TBorder;
begin
  Result.Position := FLeft;
  Result.Kind     := bkLeftWall;
end;

function TArea.RightBorder: TBorder;
begin
  Result.Position := FRight;
  Result.Kind     := bkRightWall;
end;

// ---------------------------------------------------------------------------
// TEnvironment
// ---------------------------------------------------------------------------

constructor TEnvironment.Create;
begin
  inherited Create;
  FCursorX := 0;
  FCursorY := 0;
  // Subclass must set FScreen, FWorkArea, FActiveIE.
  FScreen   := nil;
  FWorkArea := nil;
  FActiveIE := TArea.Create(0, 0, 0, 0); // stub: empty area
end;

destructor TEnvironment.Destroy;
begin
  FScreen.Free;
  FWorkArea.Free;
  FActiveIE.Free;
  inherited;
end;

function TEnvironment.IsOnFloor(AAnchorX, AAnchorY: Integer): Boolean;
begin
  Result := (FWorkArea <> nil) and BorderIsOn(FWorkArea.FloorBorder, AAnchorX, AAnchorY);
end;

function TEnvironment.IsOnWall(AAnchorX, AAnchorY: Integer): Boolean;
begin
  if FWorkArea = nil then
  begin
    Result := False;
    Exit;
  end;
  Result := BorderIsOn(FWorkArea.LeftBorder, AAnchorX, AAnchorY) or
            BorderIsOn(FWorkArea.RightBorder, AAnchorX, AAnchorY);
end;

function TEnvironment.IsOnCeiling(AAnchorX, AAnchorY: Integer): Boolean;
begin
  Result := (FWorkArea <> nil) and BorderIsOn(FWorkArea.CeilingBorder, AAnchorX, AAnchorY);
end;

// ---------------------------------------------------------------------------
// TMacEnvironment
// ---------------------------------------------------------------------------

constructor TMacEnvironment.Create;
var
  WA:  TRect;
  Scr: TScreen; // the LCL global Screen object (Forms.Screen)
begin
  inherited Create;
  Scr := Forms.Screen;

  // Full display bounds.
  FScreen := TArea.Create(0, 0, Scr.Width, Scr.Height);

  // Work area excludes the macOS menu bar and Dock.
  WA := Scr.PrimaryMonitor.WorkAreaRect;
  FWorkArea := TArea.Create(WA.Left, WA.Top, WA.Right, WA.Bottom);
end;

procedure TMacEnvironment.Tick;
var
  CP:  TPoint;
  WA:  TRect;
  Scr: TScreen;
begin
  CP := Mouse.CursorPos;
  FCursorX := CP.X;
  FCursorY := CP.Y;

  Scr := Forms.Screen;
  WA := Scr.PrimaryMonitor.WorkAreaRect;
  FWorkArea.Free;
  FWorkArea := TArea.Create(WA.Left, WA.Top, WA.Right, WA.Bottom);
end;

end.
