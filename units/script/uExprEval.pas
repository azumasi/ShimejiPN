{$mode objfpc}{$H+}
unit uExprEval;

// ECMAScript expression evaluator wrapping the BESEN engine.
// Provides the `mascot` JS global object with the full object hierarchy
// needed to evaluate conditions from actions.xml and behaviors.xml.
//
// Mirrors Java's use of Nashorn (now Rhino-compatible JS) for #{...}/${...}
// condition expressions.
//
// Usage: create one TExprEvaluator per mascot.  Call EvalBool() to evaluate
// an expression string.  UpdateState() is called automatically before each
// evaluation to push current mascot/environment state into JS.

interface

uses
  Classes, SysUtils,
  BESEN, BESENValue,
  uMascotBase, uEnvironment;

type
  TExprEvaluator = class
  private
    FBESEN:  TBESEN;
    FMascot: TMascotBase; // weak reference

    // Run the one-time init script that builds the mascot JS object.
    procedure RunInitScript;
    // Build and execute the _updateState(...) call.
    procedure UpdateState;
    // Strip #{...} or ${...} syntax to get the raw JS expression.
    function StripSyntax(const AExpr: string): string;
  public
    constructor Create(AMascot: TMascotBase);
    destructor Destroy; override;

    // Evaluate a condition expression and return its boolean value.
    // Returns True for empty/true conditions, True on eval errors (safe default).
    function EvalBool(const AExpr: string): Boolean;
  end;

implementation

// ---------------------------------------------------------------------------
// Init script
// ---------------------------------------------------------------------------
// Sets up the `mascot` global object and the `_updateState` helper function.
// Closures inside the object read from mascot.environment.workArea.* which
// are updated by _updateState each tick, so they always reflect current state.

const
  INIT_SCRIPT: string =
    'var mascot = {' +
    '  time: 0, lookRight: false, totalCount: 1, count: 1,' +
    '  anchor: { x: 0, y: 0 },' +
    '  environment: {' +
    '    cursor: { x: 0, y: 0 },' +
    '    screen: { width: 1920, height: 1080 },' +
    '    workArea: {' +
    '      top: 0, bottom: 1080, left: 0, right: 1920,' +
    '      width: 1920, height: 1080,' +
    '      bottomBorder: { isOn: function(a) { return a.y >= mascot.environment.workArea.bottom; } },' +
    '      topBorder:    { isOn: function(a) { return a.y <= mascot.environment.workArea.top; } },' +
    '      leftBorder:   { isOn: function(a) { return a.x <= mascot.environment.workArea.left; } },' +
    '      rightBorder:  { isOn: function(a) { return a.x >= mascot.environment.workArea.right; } }' +
    '    },' +
    '    floor:   { isOn: function(a) { return a.y >= mascot.environment.workArea.bottom; } },' +
    '    ceiling: { isOn: function(a) { return a.y <= mascot.environment.workArea.top; } },' +
    '    wall:    { isOn: function(a) { return a.x <= mascot.environment.workArea.left' +
    '                                       || a.x >= mascot.environment.workArea.right; } },' +
    '    activeIE: {' +
    '      visible: false, top: 0, bottom: 0, left: 0, right: 0,' +
    '      topBorder:    { isOn: function(a) { return false; } },' +
    '      leftBorder:   { isOn: function(a) { return false; } },' +
    '      rightBorder:  { isOn: function(a) { return false; } },' +
    '      bottomBorder: { isOn: function(a) { return false; } }' +
    '    }' +
    '  }' +
    '};' +
    'function _updateState(t,lr,tc,c,ax,ay,cx,cy,sw,sh,wtop,wbot,wleft,wright) {' +
    '  mascot.time = t;' +
    '  mascot.lookRight = (lr !== 0);' +
    '  mascot.totalCount = tc;' +
    '  mascot.count = c;' +
    '  mascot.anchor.x = ax;' +
    '  mascot.anchor.y = ay;' +
    '  mascot.environment.cursor.x = cx;' +
    '  mascot.environment.cursor.y = cy;' +
    '  mascot.environment.screen.width = sw;' +
    '  mascot.environment.screen.height = sh;' +
    '  mascot.environment.workArea.top = wtop;' +
    '  mascot.environment.workArea.bottom = wbot;' +
    '  mascot.environment.workArea.left = wleft;' +
    '  mascot.environment.workArea.right = wright;' +
    '  mascot.environment.workArea.width  = wright - wleft;' +
    '  mascot.environment.workArea.height = wbot - wtop;' +
    '}';

// ---------------------------------------------------------------------------
// Constructor / Destructor
// ---------------------------------------------------------------------------

constructor TExprEvaluator.Create(AMascot: TMascotBase);
begin
  inherited Create;
  FMascot := AMascot;
  FBESEN  := TBESEN.Create(0);
  RunInitScript;
end;

destructor TExprEvaluator.Destroy;
begin
  FBESEN.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
// RunInitScript
// ---------------------------------------------------------------------------

procedure TExprEvaluator.RunInitScript;
begin
  try
    FBESEN.Execute(WideString(INIT_SCRIPT));
  except
    // Init failure is non-fatal; conditions will default to True.
  end;
end;

// ---------------------------------------------------------------------------
// UpdateState
// ---------------------------------------------------------------------------

procedure TExprEvaluator.UpdateState;
var
  Env:     TEnvironment;
  LR:      Integer;
  CX, CY:  Integer;
  SW, SH:  Integer;
  WL, WT, WR, WB: Integer;
  JS:      string;
begin
  Env := FMascot.Environment;

  if FMascot.LookRight then LR := 1 else LR := 0;

  if Assigned(Env) then
  begin
    CX := Env.CursorX;
    CY := Env.CursorY;
    if Assigned(Env.ScreenArea) then
    begin
      SW := Env.ScreenArea.Width;
      SH := Env.ScreenArea.Height;
    end
    else
    begin
      SW := 1920;
      SH := 1080;
    end;
    if Assigned(Env.WorkArea) then
    begin
      WL := Env.WorkArea.Left;
      WT := Env.WorkArea.Top;
      WR := Env.WorkArea.Right;
      WB := Env.WorkArea.Bottom;
    end
    else
    begin
      WL := 0; WT := 0; WR := 1920; WB := 1080;
    end;
  end
  else
  begin
    CX := 0;  CY := 0;
    SW := 1920; SH := 1080;
    WL := 0; WT := 0; WR := 1920; WB := 1080;
  end;

  JS :=
    '_updateState(' +
    IntToStr(FMascot.Time)          + ',' +
    IntToStr(LR)                    + ',' +
    IntToStr(FMascot.GetTotalCount) + ',' +
    IntToStr(FMascot.GetCount)      + ',' +
    IntToStr(FMascot.AnchorX)       + ',' +
    IntToStr(FMascot.AnchorY)       + ',' +
    IntToStr(CX)  + ',' +
    IntToStr(CY)  + ',' +
    IntToStr(SW)  + ',' +
    IntToStr(SH)  + ',' +
    IntToStr(WT)  + ',' +
    IntToStr(WB)  + ',' +
    IntToStr(WL)  + ',' +
    IntToStr(WR)  +
    ');';

  try
    FBESEN.Execute(WideString(JS));
  except
    // State update failure is non-fatal.
  end;
end;

// ---------------------------------------------------------------------------
// StripSyntax
// ---------------------------------------------------------------------------

function TExprEvaluator.StripSyntax(const AExpr: string): string;
begin
  Result := AExpr;
  // Remove #{...} or ${...} wrapper.
  if (Length(Result) >= 3) and
     ((Result[1] = '#') or (Result[1] = '$')) and
     (Result[2] = '{') and
     (Result[Length(Result)] = '}') then
  begin
    Result := Copy(Result, 3, Length(Result) - 3);
  end;
end;

// ---------------------------------------------------------------------------
// EvalBool
// ---------------------------------------------------------------------------

function TExprEvaluator.EvalBool(const AExpr: string): Boolean;
var
  JSExpr: string;
  V:      TBESENValue;
begin
  Result := True; // safe default: unknown → include

  // Trivial cases.
  if AExpr = '' then Exit;
  if SameText(AExpr, 'true') then Exit;
  if SameText(AExpr, 'false') then
  begin
    Result := False;
    Exit;
  end;

  JSExpr := StripSyntax(AExpr);
  if JSExpr = '' then Exit;

  try
    UpdateState;
    // Wrap in parens so a bare expression is treated as a return value.
    V := FBESEN.Execute(WideString('(' + JSExpr + ')'));
    case V.ValueType of
      bvtBOOLEAN:
        Result := V.Bool;
      bvtNUMBER:
        Result := V.Num <> 0;
      bvtSTRING:
        // JS falsy strings: empty, '0', 'false', 'null', 'undefined', 'NaN'.
        Result := (V.Str <> '') and
                  (V.Str <> '0') and
                  (V.Str <> 'false') and
                  (V.Str <> 'null') and
                  (V.Str <> 'undefined') and
                  (V.Str <> 'NaN');
      bvtNULL,
      bvtUNDEFINED:
        Result := False;
      bvtOBJECT:
        Result := Assigned(V.Obj);
    else
      Result := True;
    end;
  except
    // Evaluation failure → conservative: treat as true (keep behavior eligible).
    Result := True;
  end;
end;

end.
