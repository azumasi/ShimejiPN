{$mode objfpc}{$H+}
unit uMascotBase;

// Abstract mascot base class used by actions and scripts to access mascot state.
// TMascot (uMascot.pas) extends this class.
// Keeping this separate breaks the circular dependency between uActionBase and uMascot.

interface

uses
  Classes, SysUtils,
  uTypes, uEnvironment;

type
  // Abstract mascot: exposes just the state that actions need to read/write.
  TMascotBase = class abstract
  protected
    FAnchorX:   Integer;
    FAnchorY:   Integer;
    FLookRight: Boolean;
    FTime:      Integer;  // tick counter since current behavior started
    FImageSet:  string;
    FEnvironment: TEnvironment;
  public
    // Anchor position (foot of the mascot).
    property AnchorX: Integer read FAnchorX write FAnchorX;
    property AnchorY: Integer read FAnchorY write FAnchorY;
    // Which direction the mascot faces.
    property LookRight: Boolean read FLookRight write FLookRight;
    // Ticks elapsed since current behavior/action started.
    property Time: Integer read FTime write FTime;
    // The image set this mascot uses.
    property ImageSet: string read FImageSet;
    // Environment (screen bounds, cursor, etc.)
    property Environment: TEnvironment read FEnvironment;

    // Set the environment reference (called by TManager after creation).
    procedure SetEnvironment(AEnv: TEnvironment);
    // Reset time counter (called when switching behaviors).
    procedure ResetTime;
    // Flip facing direction.
    procedure FlipDirection;

    // Total number of mascots currently alive (for conditions like `mascot.totalCount`).
    function GetTotalCount: Integer; virtual; abstract;
    // Number of mascots in the same image set.
    function GetCount: Integer; virtual; abstract;

    // Evaluate a JS condition expression (#{...} or ${...} syntax).
    // Default implementation handles trivial 'true'/'false'; returns True
    // for unknown expressions.  TMascot overrides with BESEN evaluation.
    function EvalCondition(const AExpr: string): Boolean; virtual;
  end;

implementation

procedure TMascotBase.SetEnvironment(AEnv: TEnvironment);
begin
  FEnvironment := AEnv;
end;

procedure TMascotBase.ResetTime;
begin
  FTime := 0;
end;

procedure TMascotBase.FlipDirection;
begin
  FLookRight := not FLookRight;
end;

function TMascotBase.EvalCondition(const AExpr: string): Boolean;
begin
  // Default: handle only trivial cases; assume true for anything complex.
  if (AExpr = '') or SameText(AExpr, 'true') then
    Result := True
  else if SameText(AExpr, 'false') then
    Result := False
  else
    Result := True;
end;

end.
