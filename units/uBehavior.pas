{$mode objfpc}{$H+}
unit uBehavior;

// Behavior definitions and TUserBehavior runtime.
// TBehaviorDef: static parsed data (shared across mascots).
// TUserBehavior: active behavior for one mascot (owns a fresh TActionBase).
// Mirrors Java UserBehavior.java / BehaviorBuilder.java.

interface

uses
  Classes, SysUtils, fgl,
  uActionBase, uActionDef, uAnimation, uTypes, uMascotBase;

type
  // A weighted reference to the next behavior, used in NextBehaviorList.
  TBehaviorRef = class
  private
    FName:      string;
    FFrequency: Integer;
    FCondition: string; // JS condition, or '' for unconditional
  public
    constructor Create(const AName: string; AFrequency: Integer;
                       const ACondition: string = '');
    property Name:      string  read FName;
    property Frequency: Integer read FFrequency;
    property Condition: string  read FCondition;
  end;

  TBehaviorRefList = specialize TFPGObjectList<TBehaviorRef>;

  // A behavior definition parsed from behaviors.xml.
  TBehaviorDef = class
  private
    FName:             string;
    FFrequency:        Integer;
    FHidden:           Boolean;
    FCondition:        string;
    FActionName:       string;   // Defaults to FName if Action attr absent
    FActionDef:        TActionDef; // NOT owned (belongs to TConfiguration)
    FNextBehaviors:    TBehaviorRefList; // owned
    FNextBehaviorsAdd: Boolean;
  public
    constructor Create(const AName, AActionName: string; AFrequency: Integer;
                       AHidden: Boolean; const ACondition: string;
                       ANextBehaviorsAdd: Boolean);
    destructor Destroy; override;
    property Name:             string         read FName;
    property Frequency:        Integer        read FFrequency;
    property Hidden:           Boolean        read FHidden;
    property Condition:        string         read FCondition;
    property ActionName:       string         read FActionName;
    property ActionDef:        TActionDef     read FActionDef  write FActionDef;
    property NextBehaviors:    TBehaviorRefList read FNextBehaviors;
    property NextBehaviorsAdd: Boolean        read FNextBehaviorsAdd;
  end;

  TBehaviorDefList = specialize TFPGObjectList<TBehaviorDef>;
  TBehaviorDefMap  = specialize TFPGMap<string, TBehaviorDef>;

  // Active behavior for a single mascot.
  // Owns a fresh TActionBase created from TBehaviorDef.ActionDef.
  TUserBehavior = class
  private
    FDef:          TBehaviorDef;    // NOT owned
    FAction:       TActionBase;     // OWNED - fresh per-mascot instance
    FMascot:       TMascotBase;     // weak reference
    FAllBehaviors: TBehaviorDefMap; // weak reference

    function PickNext(AList: TBehaviorRefList): TBehaviorDef;
    function PickNextBehavior: TBehaviorDef;
  public
    constructor Create(ADef: TBehaviorDef; AMascot: TMascotBase;
                       AAllBehaviors: TBehaviorDefMap);
    destructor Destroy; override;
    // Returns the next TBehaviorDef to transition to, or nil to keep running.
    function Tick: TBehaviorDef;
    function IsFinished: Boolean;
    property Def:    TBehaviorDef read FDef;
    property Action: TActionBase  read FAction;
  end;

implementation

// ---------------------------------------------------------------------------
// TBehaviorRef
// ---------------------------------------------------------------------------

constructor TBehaviorRef.Create(const AName: string; AFrequency: Integer;
                                const ACondition: string);
begin
  inherited Create;
  FName      := AName;
  FFrequency := AFrequency;
  FCondition := ACondition;
end;

// ---------------------------------------------------------------------------
// TBehaviorDef
// ---------------------------------------------------------------------------

constructor TBehaviorDef.Create(const AName, AActionName: string; AFrequency: Integer;
                                AHidden: Boolean; const ACondition: string;
                                ANextBehaviorsAdd: Boolean);
begin
  inherited Create;
  FName              := AName;
  // If ActionName is blank, default to Behavior Name (Java convention).
  if AActionName <> '' then
    FActionName := AActionName
  else
    FActionName := AName;
  FFrequency         := AFrequency;
  FHidden            := AHidden;
  FCondition         := ACondition;
  FNextBehaviorsAdd  := ANextBehaviorsAdd;
  FActionDef         := nil;
  FNextBehaviors     := TBehaviorRefList.Create(True);
end;

destructor TBehaviorDef.Destroy;
begin
  FNextBehaviors.Free;
  // FActionDef is NOT owned here (belongs to TConfiguration).
  inherited;
end;

// ---------------------------------------------------------------------------
// TUserBehavior
// ---------------------------------------------------------------------------

constructor TUserBehavior.Create(ADef: TBehaviorDef; AMascot: TMascotBase;
                                  AAllBehaviors: TBehaviorDefMap);
begin
  inherited Create;
  FDef          := ADef;
  FMascot       := AMascot;
  FAllBehaviors := AAllBehaviors;
  FAction       := nil;

  // Create a fresh action instance from the definition.
  if Assigned(ADef) and Assigned(ADef.ActionDef) then
  begin
    FAction := ADef.ActionDef.CreateAction;
    FAction.Init(AMascot);
  end;
end;

destructor TUserBehavior.Destroy;
begin
  FAction.Free; // owned — destroy the per-mascot action instance
  inherited;
end;

function TUserBehavior.Tick: TBehaviorDef;
begin
  Result := nil;
  if not Assigned(FAction) then
  begin
    Result := PickNextBehavior;
    Exit;
  end;

  FAction.Tick;
  FMascot.Time := FMascot.Time + 1;

  if FAction.IsFinished then
    Result := PickNextBehavior;
end;

function TUserBehavior.IsFinished: Boolean;
begin
  Result := Assigned(FAction) and FAction.IsFinished;
end;

function TUserBehavior.PickNext(AList: TBehaviorRefList): TBehaviorDef;
var
  PassList: TBehaviorRefList;
  TotalFreq, Roll, Cumulative, I, Idx: Integer;
  Ref: TBehaviorRef;
begin
  Result := nil;
  if not Assigned(AList) or (AList.Count = 0) then Exit;

  // Filter to refs whose conditions currently evaluate to true.
  PassList := TBehaviorRefList.Create(False); // borrows refs, doesn't own
  try
    for I := 0 to AList.Count - 1 do
    begin
      Ref := AList[I];
      if (Ref.Condition = '') or FMascot.EvalCondition(Ref.Condition) then
        PassList.Add(Ref);
    end;

    if PassList.Count = 0 then Exit;

    TotalFreq := 0;
    for I := 0 to PassList.Count - 1 do
      Inc(TotalFreq, PassList[I].Frequency);
    if TotalFreq <= 0 then Exit;

    Roll := Random(TotalFreq);
    Cumulative := 0;
    for I := 0 to PassList.Count - 1 do
    begin
      Ref := PassList[I];
      Inc(Cumulative, Ref.Frequency);
      if Roll < Cumulative then
      begin
        Idx := FAllBehaviors.IndexOf(Ref.Name);
        if Idx >= 0 then
          Result := FAllBehaviors.Data[Idx];
        Exit;
      end;
    end;
  finally
    PassList.Free;
  end;
end;

function TUserBehavior.PickNextBehavior: TBehaviorDef;
var
  CombinedList: TBehaviorRefList;
  I:            Integer;
  BDef:         TBehaviorDef;
begin
  Result := nil;
  if not Assigned(FDef) then Exit;

  // Add="false": pick only from explicit NextBehaviorList.
  if (FDef.NextBehaviors.Count > 0) and (not FDef.NextBehaviorsAdd) then
  begin
    Result := PickNext(FDef.NextBehaviors);
    Exit;
  end;

  // Add="true" or no explicit list: merge with global non-hidden behaviors.
  CombinedList := TBehaviorRefList.Create(True);
  try
    for I := 0 to FDef.NextBehaviors.Count - 1 do
      CombinedList.Add(TBehaviorRef.Create(
        FDef.NextBehaviors[I].Name,
        FDef.NextBehaviors[I].Frequency,
        FDef.NextBehaviors[I].Condition));

    for I := 0 to FAllBehaviors.Count - 1 do
    begin
      BDef := FAllBehaviors.Data[I];
      // Include global behaviors that are visible, have frequency, and
      // whose inherited condition currently holds.  PickNext will re-check
      // any per-BehaviorRef conditions.
      if not BDef.Hidden and (BDef.Frequency > 0) and
         FMascot.EvalCondition(BDef.Condition) then
        CombinedList.Add(TBehaviorRef.Create(BDef.Name, BDef.Frequency, ''));
    end;

    Result := PickNext(CombinedList);
  finally
    CombinedList.Free;
  end;
end;

end.
