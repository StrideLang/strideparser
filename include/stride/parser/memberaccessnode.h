/*
    Stride is licensed under the terms of the 3-clause BSD license.

    Copyright (C) 2017. The Regents of the University of California.
    All rights reserved.
    Redistribution and use in source and binary forms, with or without
    modification, are permitted provided that the following conditions are met:

        Redistributions of source code must retain the above copyright notice,
        this list of conditions and the following disclaimer.

        Redistributions in binary form must reproduce the above copyright
        notice, this list of conditions and the following disclaimer in the
        documentation and/or other materials provided with the distribution.

        Neither the name of the copyright holder nor the names of its
        contributors may be used to endorse or promote products derived from
        this software without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
    AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
    IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
    ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
    LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
    CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
    SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
    INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
    CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
    ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
    POSSIBILITY OF SUCH DAMAGE.

    Authors: Andres Cabrera and Joseph Tilbian
*/

#ifndef MEMBERACCESSNODE_H
#define MEMBERACCESSNODE_H

#include <string>

#include "ast.h"
#include "listnode.h"

namespace strd {

class MemberAccessNode : public AST {
public:
  MemberAccessNode(std::string entity, std::string propertyName,
                   const char *filename, int line, int column = -1);
  MemberAccessNode(std::string entity, std::string propertyName,
                   std::shared_ptr<ListNode> indexList, const char *filename,
                   int line, int column = -1);
  ~MemberAccessNode() override;

  std::string getEntity() const { return m_entity; }
  std::string getPropertyName() const { return m_propertyName; }
  std::shared_ptr<ListNode> getIndex() const { return m_indexList; }
  void setIndex(std::shared_ptr<ListNode> indexList) {
    m_indexList = std::move(indexList);
  }

  ASTNode deepCopy() override;
  std::string toText(int indentOffset = 0, int indentSize = 2,
                     bool newLine = true) const override;

private:
  std::string m_entity;
  std::string m_propertyName;
  std::shared_ptr<ListNode> m_indexList;
};

} // namespace strd

#endif // MEMBERACCESSNODE_H
