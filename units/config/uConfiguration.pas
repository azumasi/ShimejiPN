{$mode objfpc}{$H+}
unit uConfiguration;

// Parses actions.xml and behaviors.xml into TActionDef / TBehaviorDef maps.
// Provides BuildBehavior(name, mascot) → TUserBehavior.
// Mirrors Java Configuration.java.

interface

uses
  Classes, SysUtils, DOM, XMLRead, fgl,
  uTypes, uAnimation, uActionDef, uBehavior, uMascotBase, uEntry, uImagePair;

type
  TConfiguration = class
  private
    FImageSet:    string;
    FActionDefs:  TActionDefMap;    // owned
    FBehaviorDefs: TBehaviorDefMap; // owned
    FBehaviorList: TBehaviorDefList; // ordered list (same objects as map, NOT owned separately)

    // Parse a single <Action> element into a TActionDef.
    function ParseActionNode(AEntry: TEntry): TActionDef;
    // Parse a single <Animation> node into a TAnimation.
    function ParseAnimationNode(AEntry: TEntry): TAnimation;
    // Parse a single <Pose> node.
    function ParsePoseNode(AEntry: TEntry): TPose;
    // Parse a single <Hotspot> node.
    function ParseHotspotNode(AEntry: TEntry): THotspot;
    // Parse a <Behavior> node into a TBehaviorDef, with inherited conditions.
    function ParseBehaviorNode(AEntry: TEntry;
                               const AInheritedCondition: string): TBehaviorDef;
    // Parse <NextBehaviorList> children.
    procedure ParseNextBehaviorList(AEntry: TEntry; ADef: TBehaviorDef);
    // Recursively parse <Condition> wrappers and <Behavior> children.
    procedure ParseBehaviorListChildren(AParent: TEntry;
                                        const AParentCondition: string);
    // For Sequence actions that have no animations, borrow from first ActionRef.
    procedure ResolveSequenceActions;

  public
    constructor Create(const AImageSet: string);
    destructor Destroy; override;

    // Load and parse the given actions.xml.
    procedure LoadActions(const AFilePath: string);
    // Load and parse the given behaviors.xml.
    procedure LoadBehaviors(const ABehaviorsFilePath: string);
    // After loading both files, link TBehaviorDef.ActionDef pointers.
    procedure LinkBehaviorActions;

    // Create a fresh TUserBehavior for the named behavior.
    // Raises an exception if the behavior is not found.
    function BuildBehavior(const AName: string;
                           AMascot: TMascotBase): TUserBehavior;
    // Build the default starting behavior ("Fall" if standing is missing).
    function BuildDefaultBehavior(AMascot: TMascotBase): TUserBehavior;

    function GetBehaviorNames: TStringList; // caller frees

    property ImageSet:    string          read FImageSet;
    property ActionDefs:  TActionDefMap   read FActionDefs;
    property BehaviorDefs: TBehaviorDefMap read FBehaviorDefs;
  end;

implementation

uses
  uActionBase;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function SplitCoords(const S: string; out X, Y: Integer): Boolean;
var
  Parts: TStringList;
begin
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ',';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := S;
    Result := Parts.Count >= 2;
    if Result then
    begin
      X := StrToIntDef(Trim(Parts[0]), 0);
      Y := StrToIntDef(Trim(Parts[1]), 0);
    end;
  finally
    Parts.Free;
  end;
end;

// ---------------------------------------------------------------------------
// Constructor / Destructor
// ---------------------------------------------------------------------------

constructor TConfiguration.Create(const AImageSet: string);
begin
  inherited Create;
  FImageSet := AImageSet;
  FActionDefs   := TActionDefMap.Create;
  FActionDefs.Sorted := True;
  FBehaviorDefs := TBehaviorDefMap.Create;
  FBehaviorDefs.Sorted := True;
  FBehaviorList := TBehaviorDefList.Create(False); // does NOT own (map owns)
end;

destructor TConfiguration.Destroy;
var
  I: Integer;
begin
  FBehaviorList.Free;
  // Free all TBehaviorDef objects owned by the map.
  for I := 0 to FBehaviorDefs.Count - 1 do
    FBehaviorDefs.Data[I].Free;
  FBehaviorDefs.Free;
  // Free all TActionDef objects owned by the map.
  for I := 0 to FActionDefs.Count - 1 do
    FActionDefs.Data[I].Free;
  FActionDefs.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
// LoadActions
// ---------------------------------------------------------------------------

procedure TConfiguration.LoadActions(const AFilePath: string);
var
  Doc:         TXMLDocument;
  Root:        TDOMElement;
  RootEntry:   TEntry;
  ListEntry:   TEntry;
  Children:    TEntryList;
  ActionNodes: TEntryList;
  I, J:        Integer;
  Def:         TActionDef;
  Child:       TEntry;
begin
  ReadXMLFile(Doc, AFilePath);
  try
    Root      := Doc.DocumentElement;
    RootEntry := TEntry.Create(Root);
    try
      // actions.xml may contain multiple <ActionList> sections.
      Children := RootEntry.SelectChildren('ActionList');
      try
        for J := 0 to Children.Count - 1 do
        begin
          ListEntry := Children[J];
          ActionNodes := ListEntry.SelectChildren('Action');
          try
            for I := 0 to ActionNodes.Count - 1 do
            begin
              Child := ActionNodes[I];
              Def := ParseActionNode(Child);
              if Assigned(Def) then
              begin
                if FActionDefs.IndexOf(Def.Name) < 0 then
                  FActionDefs.Add(Def.Name, Def)
                else
                  Def.Free; // duplicate name - skip
              end;
            end;
          finally
            ActionNodes.Free;
          end;
        end;
      finally
        Children.Free;
      end;
    finally
      RootEntry.Free;
    end;
  finally
    Doc.Free;
  end;
  ResolveSequenceActions;
end;

// ---------------------------------------------------------------------------
// ParseActionNode
// ---------------------------------------------------------------------------

function TConfiguration.ParseActionNode(AEntry: TEntry): TActionDef;
var
  Name, TypeName, BorderTypeStr, RefName: string;
  BorderType: TBorderType;
  AnimNodes, RefNodes: TEntryList;
  I:          Integer;
  Anim:       TAnimation;
begin
  Name         := AEntry.GetAttribute('Name');
  TypeName     := AEntry.GetAttributeOr('Type', 'Stay');
  BorderTypeStr := AEntry.GetAttributeOr('BorderType', '');
  BorderType   := ParseBorderType(BorderTypeStr);

  if Name = '' then
  begin
    Result := nil;
    Exit;
  end;

  // Skip "Embedded" actions (Java-side built-ins not reimplemented yet).
  if SameText(TypeName, 'Embedded') then
  begin
    Result := nil;
    Exit;
  end;

  Result := TActionDef.Create(Name, TypeName, BorderType);

  // Parse child <Animation> elements.
  AnimNodes := AEntry.SelectChildren('Animation');
  try
    for I := 0 to AnimNodes.Count - 1 do
    begin
      Anim := ParseAnimationNode(AnimNodes[I]);
      if Assigned(Anim) then
        Result.AddAnimation(Anim);
    end;
  finally
    AnimNodes.Free;
  end;

  // Collect <ActionReference> names so Sequence actions can be resolved later.
  RefNodes := AEntry.SelectChildren('ActionReference');
  try
    for I := 0 to RefNodes.Count - 1 do
    begin
      RefName := RefNodes[I].GetAttribute('Name');
      if RefName <> '' then
        Result.AddActionRef(RefName);
    end;
  finally
    RefNodes.Free;
  end;
end;

// ---------------------------------------------------------------------------
// ResolveSequenceActions
// ---------------------------------------------------------------------------

procedure TConfiguration.ResolveSequenceActions;
var
  I, J, Idx: Integer;
  Def, RefDef: TActionDef;
  RefName: string;
begin
  for I := 0 to FActionDefs.Count - 1 do
  begin
    Def := FActionDefs.Data[I];
    if Def.Animations.Count > 0 then Continue;  // already has direct animations
    if Def.ActionRefs.Count = 0 then Continue;  // nothing to resolve from

    for J := 0 to Def.ActionRefs.Count - 1 do
    begin
      RefName := Def.ActionRefs[J];
      Idx := FActionDefs.IndexOf(RefName);
      if Idx < 0 then Continue;

      RefDef := FActionDefs.Data[Idx];
      if RefDef.Animations.Count > 0 then
      begin
        Def.ResolvedAnimations := RefDef.Animations; // borrow, not owned
        Break;
      end;
    end;
  end;
end;

// ---------------------------------------------------------------------------
// ParseAnimationNode
// ---------------------------------------------------------------------------

function TConfiguration.ParseAnimationNode(AEntry: TEntry): TAnimation;
var
  Condition: string;
  IsTurn:    Boolean;
  PoseNodes, HotspotNodes: TEntryList;
  I:         Integer;
  Pose:      TPose;
  Hotspot:   THotspot;
begin
  Condition := AEntry.GetAttributeOr('Condition', 'true');
  IsTurn    := SameText(AEntry.GetAttributeOr('IsTurn', 'false'), 'true');

  Result := TAnimation.Create(Condition, IsTurn);

  PoseNodes := AEntry.SelectChildren('Pose');
  try
    for I := 0 to PoseNodes.Count - 1 do
    begin
      Pose := ParsePoseNode(PoseNodes[I]);
      if Assigned(Pose) then
        Result.AddPose(Pose);
    end;
  finally
    PoseNodes.Free;
  end;

  HotspotNodes := AEntry.SelectChildren('Hotspot');
  try
    for I := 0 to HotspotNodes.Count - 1 do
    begin
      Hotspot := ParseHotspotNode(HotspotNodes[I]);
      if Assigned(Hotspot) then
        Result.AddHotspot(Hotspot);
    end;
  finally
    HotspotNodes.Free;
  end;
end;

// ---------------------------------------------------------------------------
// ParsePoseNode
// ---------------------------------------------------------------------------

function TConfiguration.ParsePoseNode(AEntry: TEntry): TPose;
var
  ImagePath, AnchorStr, VelocityStr, SoundStr: string;
  AnchorX, AnchorY, DX, DY, Duration: Integer;
  CacheKey: string;
  Pair: TImagePair;
begin
  ImagePath  := AEntry.GetAttribute('Image');
  AnchorStr  := AEntry.GetAttributeOr('ImageAnchor', '0,0');
  VelocityStr := AEntry.GetAttributeOr('Velocity', '0,0');
  Duration   := StrToIntDef(AEntry.GetAttributeOr('Duration', '1'), 1);
  SoundStr   := AEntry.GetAttribute('Sound');

  SplitCoords(AnchorStr, AnchorX, AnchorY);
  SplitCoords(VelocityStr, DX, DY);

  // Load image into cache if we have a path and the cache exists.
  // The cache key format is "ImageSet|/path" (matches TImagePairCache.GetOrLoad).
  CacheKey := '';
  if (ImagePath <> '') and Assigned(ImageCache) then
  begin
    try
      Pair := ImageCache.GetOrLoad(FImageSet, ImagePath, AnchorX, AnchorY);
      if Assigned(Pair) then
        CacheKey := FImageSet + '|' + ImagePath;
    except
      on E: Exception do
        ; // Image not found: leave CacheKey empty, pose will be invisible
    end;
  end;

  Result := TPose.Create(CacheKey, DX, DY, Duration, SoundStr);
end;

// ---------------------------------------------------------------------------
// ParseHotspotNode
// ---------------------------------------------------------------------------

function TConfiguration.ParseHotspotNode(AEntry: TEntry): THotspot;
var
  ShapeStr, OriginStr, SizeStr, BehaviorName: string;
  OriginX, OriginY, SizeW, SizeH: Integer;
  Shape: THotspotShape;
begin
  ShapeStr     := AEntry.GetAttributeOr('Shape', 'Rectangle');
  OriginStr    := AEntry.GetAttributeOr('Origin', '0,0');
  SizeStr      := AEntry.GetAttributeOr('Size', '0,0');
  BehaviorName := AEntry.GetAttribute('Behaviour');

  SplitCoords(OriginStr, OriginX, OriginY);
  SplitCoords(SizeStr, SizeW, SizeH);

  if SameText(ShapeStr, 'Ellipse') then
    Shape := hsEllipse
  else
    Shape := hsRectangle;

  Result := THotspot.Create(BehaviorName, Shape, OriginX, OriginY, SizeW, SizeH);
end;

// ---------------------------------------------------------------------------
// LoadBehaviors
// ---------------------------------------------------------------------------

procedure TConfiguration.LoadBehaviors(const ABehaviorsFilePath: string);
var
  Doc:       TXMLDocument;
  Root:      TDOMElement;
  RootEntry: TEntry;
  Children:  TEntryList;
  ListEntry: TEntry;
begin
  ReadXMLFile(Doc, ABehaviorsFilePath);
  try
    Root      := Doc.DocumentElement;
    RootEntry := TEntry.Create(Root);
    try
      Children := RootEntry.SelectChildren('BehaviorList');
      try
        if Children.Count = 0 then Exit;
        ListEntry := Children[0];
        ParseBehaviorListChildren(ListEntry, '');
      finally
        Children.Free;
      end;
    finally
      RootEntry.Free;
    end;
  finally
    Doc.Free;
  end;
end;

// ---------------------------------------------------------------------------
// ParseBehaviorListChildren
// ---------------------------------------------------------------------------

procedure TConfiguration.ParseBehaviorListChildren(AParent: TEntry;
                                                    const AParentCondition: string);
var
  All:     TEntryList;
  I:       Integer;
  Child:   TEntry;
  Def:     TBehaviorDef;
  CondStr: string;
begin
  All := AParent.SelectChildren('');
  try
    for I := 0 to All.Count - 1 do
    begin
      Child := All[I];
      if Child.NodeName = 'Behavior' then
      begin
        Def := ParseBehaviorNode(Child, AParentCondition);
        if Assigned(Def) then
        begin
          if FBehaviorDefs.IndexOf(Def.Name) < 0 then
          begin
            FBehaviorDefs.Add(Def.Name, Def);
            FBehaviorList.Add(Def);
          end
          else
            Def.Free;
        end;
      end
      else if Child.NodeName = 'Condition' then
      begin
        // Merge conditions: if we already have a parent condition, AND them.
        CondStr := Child.GetAttribute('Condition');
        if AParentCondition <> '' then
          CondStr := AParentCondition + ' && (' + CondStr + ')'
        else
          CondStr := CondStr;
        ParseBehaviorListChildren(Child, CondStr);
      end;
    end;
  finally
    All.Free;
  end;
end;

// ---------------------------------------------------------------------------
// ParseBehaviorNode
// ---------------------------------------------------------------------------

function TConfiguration.ParseBehaviorNode(AEntry: TEntry;
                                           const AInheritedCondition: string): TBehaviorDef;
var
  Name, ActionName, CondStr: string;
  Frequency: Integer;
  Hidden: Boolean;
  NextLists: TEntryList;
  I: Integer;
  Add: Boolean;
begin
  Name       := AEntry.GetAttribute('Name');
  ActionName := AEntry.GetAttributeOr('Action', Name); // default = own name
  Frequency  := StrToIntDef(AEntry.GetAttributeOr('Frequency', '0'), 0);
  Hidden     := SameText(AEntry.GetAttributeOr('Hidden', 'false'), 'true');

  // Behavior-level condition (AND-ed with inherited wrapper condition).
  CondStr := AEntry.GetAttributeOr('Condition', '');
  if (AInheritedCondition <> '') and (CondStr <> '') then
    CondStr := AInheritedCondition + ' && (' + CondStr + ')'
  else if AInheritedCondition <> '' then
    CondStr := AInheritedCondition;

  if Name = '' then
  begin
    Result := nil;
    Exit;
  end;

  // Parse <NextBehaviorList Add="...">
  Add := False; // default: replace
  NextLists := AEntry.SelectChildren('NextBehaviorList');
  try
    if NextLists.Count > 0 then
      Add := SameText(NextLists[0].GetAttributeOr('Add', 'false'), 'true')
    else
      Add := True; // No NextBehaviorList = pick from global pool
  finally
    NextLists.Free;
  end;

  Result := TBehaviorDef.Create(Name, ActionName, Frequency, Hidden, CondStr, Add);

  // Parse next behavior references.
  NextLists := AEntry.SelectChildren('NextBehaviorList');
  try
    for I := 0 to NextLists.Count - 1 do
      ParseNextBehaviorList(NextLists[I], Result);
  finally
    NextLists.Free;
  end;
end;

// ---------------------------------------------------------------------------
// ParseNextBehaviorList
// ---------------------------------------------------------------------------

procedure TConfiguration.ParseNextBehaviorList(AEntry: TEntry; ADef: TBehaviorDef);
var
  RefNodes: TEntryList;
  I:        Integer;
  RefEntry: TEntry;
  RefName, RefCond: string;
  RefFreq: Integer;
begin
  RefNodes := AEntry.SelectChildren('BehaviorReference');
  try
    for I := 0 to RefNodes.Count - 1 do
    begin
      RefEntry := RefNodes[I];
      RefName  := RefEntry.GetAttribute('Name');
      RefFreq  := StrToIntDef(RefEntry.GetAttributeOr('Frequency', '0'), 0);
      RefCond  := RefEntry.GetAttributeOr('Condition', '');
      if RefName <> '' then
        ADef.NextBehaviors.Add(TBehaviorRef.Create(RefName, RefFreq, RefCond));
    end;
  finally
    RefNodes.Free;
  end;
end;

// ---------------------------------------------------------------------------
// LinkBehaviorActions
// ---------------------------------------------------------------------------

procedure TConfiguration.LinkBehaviorActions;
var
  I, Idx: Integer;
  Def:    TBehaviorDef;
begin
  for I := 0 to FBehaviorDefs.Count - 1 do
  begin
    Def := FBehaviorDefs.Data[I];
    if Def.ActionDef = nil then
    begin
      Idx := FActionDefs.IndexOf(Def.ActionName);
      if Idx >= 0 then
        Def.ActionDef := FActionDefs.Data[Idx];
      // If not found, ActionDef stays nil → TUserBehavior will have no action.
    end;
  end;
end;

// ---------------------------------------------------------------------------
// BuildBehavior
// ---------------------------------------------------------------------------

function TConfiguration.BuildBehavior(const AName: string;
                                       AMascot: TMascotBase): TUserBehavior;
var
  Idx: Integer;
  Def: TBehaviorDef;
begin
  Idx := FBehaviorDefs.IndexOf(AName);
  if Idx < 0 then
    raise Exception.CreateFmt('Behavior not found: %s', [AName]);
  Def := FBehaviorDefs.Data[Idx];
  Result := TUserBehavior.Create(Def, AMascot, FBehaviorDefs);
end;

function TConfiguration.BuildDefaultBehavior(AMascot: TMascotBase): TUserBehavior;
var
  // Priority list: try these behavior names in order.
  Candidates: array[0..4] of string;
  I, Idx: Integer;
  BDef: TBehaviorDef;
begin
  Result := nil;
  Candidates[0] := 'StandUp';
  Candidates[1] := 'Stand';
  Candidates[2] := 'Fall';
  Candidates[3] := 'Walk';
  Candidates[4] := '';

  for I := 0 to High(Candidates) do
  begin
    if Candidates[I] = '' then Break; // end sentinel

    Idx := FBehaviorDefs.IndexOf(Candidates[I]);
    if Idx < 0 then Continue;

    BDef := FBehaviorDefs.Data[Idx];
    // Only use this behavior if it has a valid (loaded) action definition.
    if not Assigned(BDef.ActionDef) then Continue;

    Result := TUserBehavior.Create(BDef, AMascot, FBehaviorDefs);
    Exit;
  end;

  // Last resort: find any behavior with a valid action.
  for I := 0 to FBehaviorDefs.Count - 1 do
  begin
    BDef := FBehaviorDefs.Data[I];
    if Assigned(BDef.ActionDef) then
    begin
      Result := TUserBehavior.Create(BDef, AMascot, FBehaviorDefs);
      Exit;
    end;
  end;
end;

function TConfiguration.GetBehaviorNames: TStringList;
var
  I: Integer;
begin
  Result := TStringList.Create;
  for I := 0 to FBehaviorDefs.Count - 1 do
    Result.Add(FBehaviorDefs.Keys[I]);
end;

end.
