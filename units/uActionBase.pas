{$mode objfpc}{$H+}
unit uActionBase;

// Abstract base class for all mascot actions.
// Actions are short-lived command objects attached to a TMascot.

interface

uses
  Classes, SysUtils,
  uAnimation, uTypes, uMascotBase;

type
  // Abstract action base.
  TActionBase = class abstract
  protected
    FMascot:     TMascotBase;   // weak reference, NOT owned
    FAnimations: TAnimationList; // NOT owned; owned by TActionDef in config
    FStarted:    Boolean;
    FFinished:   Boolean;
    FTickCount:  Integer;

    // Returns the animation whose Condition evaluates to true for the current
    // mascot state. Falls back to the first unconditional animation.
    // Subclasses may override if they need different selection logic.
    function ChooseAnimation: TAnimation; virtual;
  public
    constructor Create(AAnimations: TAnimationList); virtual;
    destructor Destroy; override;

    // Called once when the action is first assigned to a mascot.
    // Subclasses should call inherited to set FMascot.
    procedure Init(AMascot: TMascotBase); virtual;

    // Called every tick. Updates mascot state (position, direction, etc.)
    procedure Tick; virtual; abstract;

    // True when the action has completed.
    function IsFinished: Boolean; virtual;

    // Returns the animation active this tick.
    // Subclasses override to return their cached animation.
    function CurrentAnimation: TAnimation; virtual;

    property Mascot:    TMascotBase read FMascot;
    property TickCount: Integer     read FTickCount;
    property Finished:  Boolean     read FFinished;
    property Animations: TAnimationList read FAnimations;
  end;

  TActionClass = class of TActionBase;

implementation

constructor TActionBase.Create(AAnimations: TAnimationList);
begin
  inherited Create;
  FAnimations := AAnimations;
  FMascot     := nil;
  FStarted    := False;
  FFinished   := False;
  FTickCount  := 0;
end;

destructor TActionBase.Destroy;
begin
  // FAnimations is NOT owned here (belongs to config).
  // FMascot is a weak reference.
  inherited;
end;

procedure TActionBase.Init(AMascot: TMascotBase);
begin
  FMascot    := AMascot;
  FStarted   := True;
  FFinished  := False;
  FTickCount := 0;
end;

function TActionBase.IsFinished: Boolean;
begin
  Result := FFinished;
end;

function TActionBase.CurrentAnimation: TAnimation;
begin
  Result := ChooseAnimation;
end;

function TActionBase.ChooseAnimation: TAnimation;
var
  I:    Integer;
  Anim: TAnimation;
  Pass: Boolean;
begin
  Result := nil;
  if not Assigned(FAnimations) or (FAnimations.Count = 0) then Exit;

  // Return the first animation whose condition passes.
  // Animations with no condition always match.
  for I := 0 to FAnimations.Count - 1 do
  begin
    Anim := FAnimations[I];
    if not Anim.HasCondition then
      Pass := True
    else if Assigned(FMascot) then
      Pass := FMascot.EvalCondition(Anim.Condition)
    else
      Pass := True; // no mascot context → include
    if Pass then
    begin
      Result := Anim;
      Exit;
    end;
  end;

  // No animation's condition matched → fall back to the first one.
  Result := FAnimations[0];
end;

end.
