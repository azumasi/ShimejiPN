{$mode objfpc}{$H+}
unit uEntry;

// DOM element wrapper: provides attribute and child-element access.
// Mirrors Java Entry.java (a thin DOM node wrapper).

interface

uses
  Classes, SysUtils, DOM, fgl;

type
  TEntry = class;
  TEntryList = specialize TFPGObjectList<TEntry>;

  TEntry = class
  private
    FNode: TDOMElement;
    function GetNodeName: string;
  public
    constructor Create(ANode: TDOMElement);

    // True if the element has the given attribute.
    function HasAttribute(const AAttr: string): Boolean;
    // Returns the attribute value, or '' if missing.
    function GetAttribute(const AAttr: string): string;
    // Returns the attribute value as string, with fallback.
    function GetAttributeOr(const AAttr, ADefault: string): string;

    // Returns all direct child elements whose tag = ATag.
    // Caller owns the returned TEntryList but NOT the TEntry objects inside.
    function SelectChildren(const ATag: string): TEntryList;

    // Returns all attributes as a string (for debug/error messages).
    function GetAttributesString: string;

    property NodeName: string read GetNodeName;
    property DOMNode:  TDOMElement read FNode;
  end;

implementation

constructor TEntry.Create(ANode: TDOMElement);
begin
  inherited Create;
  FNode := ANode;
end;

function TEntry.GetNodeName: string;
begin
  Result := string(FNode.TagName);
end;

function TEntry.HasAttribute(const AAttr: string): Boolean;
begin
  Result := FNode.HasAttribute(DOMString(AAttr));
end;

function TEntry.GetAttribute(const AAttr: string): string;
begin
  if FNode.HasAttribute(DOMString(AAttr)) then
    Result := string(FNode.GetAttribute(DOMString(AAttr)))
  else
    Result := '';
end;

function TEntry.GetAttributeOr(const AAttr, ADefault: string): string;
begin
  if FNode.HasAttribute(DOMString(AAttr)) then
    Result := string(FNode.GetAttribute(DOMString(AAttr)))
  else
    Result := ADefault;
end;

function TEntry.SelectChildren(const ATag: string): TEntryList;
var
  Child: TDOMNode;
  Elem:  TDOMElement;
  Entry: TEntry;
begin
  Result := TEntryList.Create(True); // owns TEntry objects; free list to free entries
  Child  := FNode.FirstChild;
  while Child <> nil do
  begin
    if Child.NodeType = ELEMENT_NODE then
    begin
      Elem := TDOMElement(Child);
      if (ATag = '') or (string(Elem.TagName) = ATag) then
      begin
        Entry := TEntry.Create(Elem);
        Result.Add(Entry);
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

function TEntry.GetAttributesString: string;
var
  I: Integer;
  Attrs: TDOMNamedNodeMap;
  AttrNode: TDOMNode;
  Parts: TStringList;
begin
  Parts := TStringList.Create;
  try
    Attrs := FNode.Attributes;
    for I := 0 to Attrs.Length - 1 do
    begin
      AttrNode := Attrs.Item[I];
      Parts.Add(string(AttrNode.NodeName) + '="' + string(AttrNode.NodeValue) + '"');
    end;
    Result := Parts.CommaText;
  finally
    Parts.Free;
  end;
end;

end.
